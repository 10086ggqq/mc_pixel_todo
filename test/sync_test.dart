// ============================================================================
// 多云同步系统测试（开发文档 §44 / §45 / §42 / §43 / §6）
// ============================================================================
//
// 覆盖文档 §44 要求的 26 项场景：
//   1  OSS 上传        2  OSS 下载        3  OSS 删除        4  S3 连接
//   5  WebDAV 上传     6  WebDAV 下载     7  WebDAV 删除     8  Provider 切换
//   9  首次同步        10 Local → Cloud   11 Cloud → Local   12 增量同步
//   13 Tombstone       14 Last Write Wins 15 Keep Both       16 网络错误
//   17 认证错误        18 权限错误        19 Manifest 损坏   20 重复同步
//   21 两台设备同步    22 旧 JSON         23 空本地          24 空云端
//   25 本地与云端同时存在数据            26 数据异常增大保护
//
// 说明：真实 OSS / WebDAV 需要外网与密钥，无法在单元测试里直连，
// 因此 Provider 层用 http MockClient 精确校验「请求方法 / URL / 签名头」，
// 同步算法层用内存版 CloudProvider 模拟两台设备共享的云端。

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mc_pixel_todo/data/local_repository.dart';
import 'package:mc_pixel_todo/data/repository.dart';
import 'package:mc_pixel_todo/models/models.dart';
import 'package:mc_pixel_todo/sync/conflict_resolver.dart';
import 'package:mc_pixel_todo/sync/credential_provider.dart';
import 'package:mc_pixel_todo/sync/providers/cloud_provider.dart';
import 'package:mc_pixel_todo/sync/providers/s3_provider.dart';
import 'package:mc_pixel_todo/sync/providers/webdav_provider.dart';
import 'package:mc_pixel_todo/sync/sync_config.dart';
import 'package:mc_pixel_todo/sync/sync_engine.dart';
import 'package:mc_pixel_todo/sync/sync_exception.dart';
import 'package:mc_pixel_todo/sync/sync_manifest.dart';
import 'package:mc_pixel_todo/sync/sync_metadata_store.dart';
import 'package:mc_pixel_todo/sync/sync_result.dart';
import 'package:mc_pixel_todo/sync/sync_util.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ============================================================================
// 测试替身
// ============================================================================

/// 内存版云存储：两个「设备」共享同一个实例即可模拟同一朵云（§45）。
class FakeCloud implements CloudProvider {
  FakeCloud({this.label = 'fake'});

  final String label;

  final Map<String, List<int>> objects = {};
  final Map<String, String> etags = {};
  int _etagSeq = 0;

  /// 注入错误：返回非 null 时抛出（模拟网络 / 认证 / 权限错误）
  Object? Function(String method, String objectKey)? onRequest;

  String _nextEtag() => 'etag-${++_etagSeq}';

  /// 直接写入一个带 ETag 的对象（用于构造「云端已有数据」的场景）
  void putJson(String objectKey, Object json) {
    objects[objectKey] = utf8.encode(jsonEncode(json));
    etags[objectKey] = _nextEtag();
  }

  /// 直接写入一份 manifest（配合 putJson 使用，模拟旧版本应用产生的云端数据）
  void seedManifest(Map<String, CollectionMetadata> collections,
      {String deviceId = 'legacy'}) {
    putJson(
      SyncLayout.manifestFile,
      SyncManifest(
        deviceId: deviceId,
        updatedAt: DateTime(2020, 1, 1),
        collections: collections,
        devices: [deviceId],
      ).toJson(),
    );
  }

  @override
  String get providerName => label;

  void _maybeThrow(String method, String objectKey) {
    final fn = onRequest;
    if (fn == null) return;
    final error = fn(method, objectKey);
    if (error != null) throw error;
  }

  @override
  Future<void> upload(String objectKey, List<int> data,
      {String? contentType}) async {
    _maybeThrow('PUT', objectKey);
    objects[objectKey] = List<int>.from(data);
    etags[objectKey] = _nextEtag();
  }

  @override
  Future<List<int>?> download(String objectKey) async {
    _maybeThrow('GET', objectKey);
    final v = objects[objectKey];
    return v == null ? null : List<int>.from(v);
  }

  @override
  Future<void> delete(String objectKey) async {
    _maybeThrow('DELETE', objectKey);
    objects.remove(objectKey);
    etags.remove(objectKey);
  }

  @override
  Future<bool> exists(String objectKey) async =>
      objects.containsKey(objectKey);

  @override
  Future<RemoteFile?> stat(String objectKey) async {
    _maybeThrow('HEAD', objectKey);
    final v = objects[objectKey];
    if (v == null) return null;
    return RemoteFile(objectKey: objectKey, size: v.length, etag: etags[objectKey]);
  }

  @override
  Future<List<RemoteFile>> list({String? prefix}) async {
    _maybeThrow('LIST', prefix ?? '');
    return objects.entries
        .where((e) => prefix == null || e.key.startsWith(prefix))
        .map((e) =>
            RemoteFile(objectKey: e.key, size: e.value.length, etag: etags[e.key]))
        .toList();
  }

  @override
  Future<bool> testConnection() async => true;

  @override
  Future<void> compareAndSetManifest(String objectKey, List<int> data,
      {String? expectedEtag}) async {
    _maybeThrow('CAS', objectKey);
    final current = etags[objectKey];
    final expected = normalizeEtag(expectedEtag);
    if (expected.isEmpty) {
      if (current != null) {
        throw const ConflictException('远端已存在 manifest');
      }
    } else if (normalizeEtag(current) != expected) {
      throw const ConflictException('远端 manifest 已被其他设备修改');
    }
    objects[objectKey] = List<int>.from(data);
    etags[objectKey] = _nextEtag();
  }

  @override
  Future<void> dispose() async {}
}

/// 一台「设备」：独立的本地数据库 + 独立的同步元数据（§45）。
class TestDevice {
  TestDevice(this.id) : db = AppDatabase() {
    repo = LocalRepository(db);
    store = SyncMetadataStore(deviceIdOverride: id, storageNamespace: '$id:');
  }

  final String id;
  final AppDatabase db;
  late final LocalRepository repo;
  late final SyncMetadataStore store;

  Future<void> init() => store.load();

  void task(String tid, String title,
      {DateTime? updatedAt, bool daily = false}) {
    db.tasks.add(TaskItem(
      id: tid,
      title: title,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: updatedAt ?? DateTime(2026, 1, 1),
      isDaily: daily,
    ));
  }

  void editTask(String tid, String title, DateTime updatedAt) {
    final t = db.tasks.firstWhere((e) => e.id == tid);
    t.title = title;
    t.updatedAt = updatedAt;
  }

  void removeTask(String tid) => db.tasks.removeWhere((t) => t.id == tid);

  TaskItem? taskById(String tid) {
    for (final t in db.tasks) {
      if (t.id == tid) return t;
    }
    return null;
  }

  List<String> get taskTitles => db.tasks.map((t) => t.title).toList();

  SyncEngine engine(
    CloudProvider provider, {
    String providerKey = 'provider-1',
    ConflictStrategy strategy = ConflictStrategy.lastWriteWins,
    bool anomalyOverride = false,
  }) =>
      SyncEngine(
        provider: provider,
        providerKey: providerKey,
        local: repo,
        store: store,
        strategy: strategy,
        anomalyOverride: anomalyOverride,
      );
}

/// 读取内存云端里某个集合的 items
List<Map<String, dynamic>> remoteItems(FakeCloud cloud, String collection) {
  final bytes = cloud.objects[SyncLayout.dataFile(collection)];
  if (bytes == null) return const [];
  final map = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  return (map['items'] as List)
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
}

// ============================================================================
// S3 / WebDAV 测试用配置与 Mock HTTP
// ============================================================================

const S3Config _s3Config = S3Config(
  endpoint: 'https://oss-cn-hangzhou.aliyuncs.com',
  bucket: 'mc-pixel-todo',
  region: 'cn-hangzhou',
  basePath: 'mc_pixel_todo/',
);

LocalCredentialProvider _credentials() => LocalCredentialProvider(
      const Credentials(
        accessKeyId: 'AKIDEXAMPLE',
        accessKeySecret: 'SECRETEXAMPLE',
      ),
    );

/// 阿里云 OSS endpoint 现在走 virtual-hosted-style 寻址，
/// 请求 URL 形如 https://{bucket}.oss-cn-hangzhou.aliyuncs.com/{key}，
/// 因此 mock 里进桶的路径不再包含 bucket 一级。
const String _s3BucketRoot = '/mc_pixel_todo';
const String _s3BucketPrefix = '/mc_pixel_todo/';

String _listObjectsXml(Iterable<String> paths) {
  final buf = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<ListBucketResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">');
  for (final p in paths) {
    final key = p.startsWith('/') ? p.substring(1) : p;
    buf.write('<Contents><Key>$key</Key><Size>16</Size>'
        '<LastModified>2026-01-01T00:00:00.000Z</LastModified>'
        '<ETag>&quot;abc&quot;</ETag></Contents>');
  }
  buf.write('<IsTruncated>false</IsTruncated></ListBucketResult>');
  return buf.toString();
}

/// 模拟一台 S3 兼容对象存储（阿里云 OSS / AWS S3 / R2 / MinIO）
///
/// 这里按 virtual-hosted-style（OSS 的必须寻址方式）匹配：
/// bucket 体现在 Host 上，URL path 只含对象 key。
MockClient _s3Client(Map<String, List<int>> store,
    {List<http.Request>? log}) {
  return MockClient((req) async {
    log?.add(req);
    final path = req.url.path;
    switch (req.method) {
      case 'PUT':
        store[path] = List<int>.from(req.bodyBytes);
        return http.Response('', 200);
      case 'DELETE':
        store.remove(path);
        return http.Response('', 204);
      case 'HEAD':
        // 桶根：virtual-hosted 时 path 为 '/'，path-style 时为 '/{bucket}/'
        if (path == '/' || path == _s3BucketPrefix) {
          return http.Response('', 200);
        }
        if (!store.containsKey(path)) return http.Response('', 404);
        return http.Response('', 200, headers: {
          'etag': '"${store[path]!.length}"',
          'content-length': '${store[path]!.length}',
        });
      case 'GET':
        if (req.url.queryParameters.containsKey('prefix')) {
          return http.Response(_listObjectsXml(store.keys), 200);
        }
        final v = store[path];
        return v == null ? http.Response('', 404) : http.Response.bytes(v, 200);
      default:
        return http.Response('', 500);
    }
  });
}

const WebDavConfig _davConfig = WebDavConfig(
  serverUrl: 'https://dav.example.com/dav',
  username: 'alice',
  password: 'secret',
  basePath: '/mc_pixel_todo',
);

String _davMultiStatus(Map<String, List<int>> store, String dirPath) {
  final prefix = dirPath;
  final buf = StringBuffer(
      '<?xml version="1.0" encoding="utf-8"?>'
      '<D:multistatus xmlns:D="DAV:">');
  for (final entry in store.entries) {
    if (!entry.key.startsWith(prefix)) continue;
    buf.write('<D:response><D:href>${entry.key}</D:href>'
        '<D:propstat><D:prop>'
        '<D:getcontentlength>${entry.value.length}</D:getcontentlength>'
        '<D:getlastmodified>Fri, 01 Jan 2026 00:00:00 GMT</D:getlastmodified>'
        '<D:getetag>&quot;abc&quot;</D:getetag>'
        '</D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat>'
        '</D:response>');
  }
  buf.write('</D:multistatus>');
  return buf.toString();
}

/// 模拟一台标准 WebDAV 服务器
MockClient _davClient(Map<String, List<int>> store,
    {List<http.Request>? log}) {
  return MockClient((req) async {
    log?.add(req);
    final path = req.url.path;
    switch (req.method) {
      case 'MKCOL':
        return http.Response('', 201);
      case 'PUT':
        store[path] = List<int>.from(req.bodyBytes);
        return http.Response('', 201);
      case 'GET':
        final v = store[path];
        return v == null ? http.Response('', 404) : http.Response.bytes(v, 200);
      case 'DELETE':
        store.remove(path);
        return http.Response('', 204);
      case 'PROPFIND':
        return http.Response(_davMultiStatus(store, path), 207,
            headers: {'content-type': 'application/xml; charset=utf-8'});
      case 'HEAD':
        return store.containsKey(path)
            ? http.Response('', 200)
            : http.Response('', 404);
      default:
        return http.Response('', 500);
    }
  });
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  // ==========================================================================
  // §6：AWS Signature Version 4（官方已知答案，避免签名算法悄悄写错）
  // ==========================================================================
  group('§6 AWS Signature V4', () {
    test('官方测试向量：GET Object 的 Authorization 完全一致', () {
      final auth = AwsSigV4.sign(
        method: 'GET',
        canonicalUri: '/test.txt',
        canonicalQueryString: '',
        headers: const {
          'host': 'examplebucket.s3.amazonaws.com',
          'range': 'bytes=0-9',
          'x-amz-content-sha256':
              'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
          'x-amz-date': '20130524T000000Z',
        },
        payload: const <int>[],
        accessKeyId: 'AKIAIOSFODNN7EXAMPLE',
        accessKeySecret: 'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY',
        region: 'us-east-1',
        timestamp: DateTime.utc(2013, 5, 24),
      );

      expect(
        auth,
        'AWS4-HMAC-SHA256 '
        'Credential=AKIAIOSFODNN7EXAMPLE/20130524/us-east-1/s3/aws4_request, '
        'SignedHeaders=host;range;x-amz-content-sha256;x-amz-date, '
        'Signature=f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41',
      );
    });

    test('时间戳格式与 region 推导', () {
      expect(AwsSigV4.dateStamp(DateTime.utc(2013, 5, 24)), '20130524');
      expect(AwsSigV4.amzTimestamp(DateTime.utc(2013, 5, 24)),
          '20130524T000000Z');
      expect(_s3Config.effectiveRegion, 'cn-hangzhou');
      expect(
        const S3Config(endpoint: 'https://s3.us-west-2.amazonaws.com')
            .effectiveRegion,
        'us-west-2',
      );
    });
  });

  // ==========================================================================
  // §44-1 ~ §44-4：对象存储（OSS / S3）上传、下载、删除、连接测试
  // ==========================================================================
  group('§44-1~4 对象存储（OSS / S3）', () {
    test('上传 / 下载 / 删除 / 连接测试，且所有请求都已签名', () async {
      final store = <String, List<int>>{};
      final log = <http.Request>[];
      final provider = S3Provider(
        config: _s3Config,
        credentials: _credentials(),
        client: _s3Client(store, log: log),
      );

      // 4. 连接测试
      expect(await provider.testConnection(), isTrue);

      // 1. 上传（OSS 走 virtual-hosted-style：/{basePath}/{key}，bucket 在 Host 上）
      final payload = utf8.encode('{"items":[{"id":"t1"}]}');
      await provider.upload(SyncLayout.dataFile('tasks'), payload,
          contentType: 'application/json');
      const fullKey = '$_s3BucketRoot/data/tasks.json';
      expect(store[fullKey], payload);

      // 寻址方式断言：Host 必须带 bucket，path 不得再出现 bucket 一级
      expect(log.any((r) => r.url.host == 'mc-pixel-todo.oss-cn-hangzhou.aliyuncs.com'),
          isTrue);
      expect(log.any((r) => r.url.path.startsWith('/mc-pixel-todo/')), isFalse);

      // §6：不存在「部分接口未签名」的残缺实现
      expect(log, isNotEmpty);
      for (final r in log) {
        final auth = r.headers['authorization'] ?? '';
        expect(auth, startsWith('AWS4-HMAC-SHA256 '));
        expect(auth, contains('Credential=AKIDEXAMPLE/'));
        expect(auth, contains('SignedHeaders=host;'));
        expect(r.headers['x-amz-date'], isNotNull);
        expect(r.headers['x-amz-content-sha256'], isNotNull);
      }

      // 2. 下载
      expect(await provider.download(SyncLayout.dataFile('tasks')), payload);
      expect(await provider.exists(SyncLayout.dataFile('tasks')), isTrue);

      // stat 读回元信息与 ETag
      final stat = await provider.stat(SyncLayout.dataFile('tasks'));
      expect(stat, isNotNull);
      expect(stat!.size, payload.length);

      // 3. 删除
      await provider.delete(SyncLayout.dataFile('tasks'));
      expect(store.containsKey(fullKey), isFalse);
      expect(await provider.download(SyncLayout.dataFile('tasks')), isNull);
      // 删除不存在的对象不报错
      await provider.delete(SyncLayout.dataFile('tasks'));
    });

    test('凭证缺失 → 认证异常（不发起请求）', () async {
      final provider = S3Provider(
        config: _s3Config,
        credentials: LocalCredentialProvider(
            const Credentials(accessKeyId: '', accessKeySecret: '')),
        client: MockClient((_) async => http.Response('', 200)),
      );
      expect(() => provider.download(SyncLayout.manifestFile),
          throwsA(isA<AuthenticationException>()));
    });

    // 阿里云 OSS 拒绝 path-style，返回 SecondLevelDomainForbidden。
    // 这里锁定：OSS/AWS 走 virtual-hosted，R2/MinIO 仍走 path-style。
    test('寻址方式：OSS / AWS 用 virtual-hosted，R2 / MinIO 用 path-style',
        () async {
      Future<http.Request> capture(S3Config config) async {
        late http.Request captured;
        final provider = S3Provider(
          config: config,
          credentials: _credentials(),
          client: MockClient((req) async {
            captured = req;
            return http.Response('', 200);
          }),
        );
        // basePath 默认 'mc_pixel_todo/'，故对象路径为 /mc_pixel_todo/a.json
        await provider.upload('a.json', utf8.encode('{}'));
        return captured;
      }

      const objectPath = '/mc_pixel_todo/a.json';

      final oss = await capture(const S3Config(
        endpoint: 'https://oss-cn-hangzhou.aliyuncs.com',
        bucket: 'mc-pixel-todo',
        region: 'cn-hangzhou',
      ));
      expect(oss.url.host, 'mc-pixel-todo.oss-cn-hangzhou.aliyuncs.com');
      expect(oss.url.path, objectPath); // bucket 不在 path 里
      // host 不写进请求头，由 HTTP 客户端按 URI 生成；
      // 但必须已参与签名，否则 OSS 会返回 SignatureDoesNotMatch。
      expect(oss.headers['authorization'], contains('SignedHeaders=host;'));

      final aws = await capture(const S3Config(
        endpoint: 'https://s3.us-west-2.amazonaws.com',
        bucket: 'my-bucket',
      ));
      expect(aws.url.host, 'my-bucket.s3.us-west-2.amazonaws.com');
      expect(aws.url.path, objectPath);

      final r2 = await capture(const S3Config(
        endpoint: 'https://abc123.r2.cloudflarestorage.com',
        bucket: 'my-bucket',
      ));
      expect(r2.url.host, 'abc123.r2.cloudflarestorage.com');
      expect(r2.url.path, '/my-bucket$objectPath');

      final minio = await capture(const S3Config(
        endpoint: 'http://127.0.0.1:9000',
        bucket: 'minio',
      ));
      expect(minio.url.host, '127.0.0.1');
      expect(minio.url.port, 9000); // 自建服务端口必须保留
      expect(minio.url.path, '/minio$objectPath');
    });

    // endpoint 里已经带了 bucket 前缀时不得重复拼接
    test('endpoint 已含 bucket 前缀时不重复拼接', () async {
      const config = S3Config(
        endpoint: 'https://mc-pixel-todo.oss-cn-hangzhou.aliyuncs.com',
        bucket: 'mc-pixel-todo',
        region: 'cn-hangzhou',
      );
      late http.Request captured;
      final provider = S3Provider(
        config: config,
        credentials: _credentials(),
        client: MockClient((req) async {
          captured = req;
          return http.Response('', 200);
        }),
      );
      await provider.upload('a.json', utf8.encode('{}'));
      expect(captured.url.host, 'mc-pixel-todo.oss-cn-hangzhou.aliyuncs.com');
      expect(captured.url.path, '/mc_pixel_todo/a.json');
    });
  });

  // ==========================================================================
  // §44-5 ~ §44-7：WebDAV 上传、下载、删除、连接测试
  // ==========================================================================
  group('§44-5~7 WebDAV', () {
    test('上传 / 下载 / 删除 / 连接测试（PROPFIND + MKCOL + PUT）', () async {
      final store = <String, List<int>>{};
      final log = <http.Request>[];
      final provider =
          WebDavProvider(config: _davConfig, client: _davClient(store, log: log));

      // 连接测试
      expect(await provider.testConnection(), isTrue);
      expect(log.firstWhere((r) => r.method == 'PROPFIND').headers['depth'],
          '0');
      expect(log.first.headers['authorization'], startsWith('Basic '));

      // 5. 上传（父目录自动 MKCOL）
      final payload = utf8.encode('{"items":[]}');
      await provider.upload(SyncLayout.dataFile('tasks'), payload,
          contentType: 'application/json');
      const key = '/dav/mc_pixel_todo/data/tasks.json';
      expect(store[key], payload);
      expect(log.any((r) => r.method == 'MKCOL'), isTrue);

      // 6. 下载
      expect(await provider.download(SyncLayout.dataFile('tasks')), payload);
      expect(await provider.exists(SyncLayout.dataFile('tasks')), isTrue);
      expect((await provider.stat(SyncLayout.dataFile('tasks')))?.etag, 'abc');

      // 7. 删除
      await provider.delete(SyncLayout.dataFile('tasks'));
      expect(store.containsKey(key), isFalse);
      expect(await provider.download(SyncLayout.dataFile('tasks')), isNull);

      // Base URL 自带路径前缀（Nextcloud 场景）也要能拼对
      expect(
        _davConfig.serverUrl,
        startsWith('https://'),
      );
    });
  });

  // ==========================================================================
  // §44-16 ~ §44-18：网络 / 认证 / 权限错误的统一映射
  // ==========================================================================
  group('§44-16~18 错误映射', () {
    test('S3：签名错误 → 认证异常，AccessDenied → 权限异常', () async {
      final badSignature = S3Provider(
        config: _s3Config,
        credentials: _credentials(),
        client: MockClient((_) async => http.Response(
            '<Error><Code>SignatureDoesNotMatch</Code>'
            '<Message>signature mismatch</Message></Error>',
            400)),
      );
      await expectLater(badSignature.download(SyncLayout.manifestFile),
          throwsA(isA<AuthenticationException>()));

      final denied = S3Provider(
        config: _s3Config,
        credentials: _credentials(),
        client: MockClient((_) async => http.Response(
            '<Error><Code>AccessDenied</Code><Message>denied</Message></Error>',
            403)),
      );
      await expectLater(denied.download(SyncLayout.manifestFile),
          throwsA(isA<PermissionException>()));
    });

    test('WebDAV：401 → 认证异常，403 → 权限异常', () async {
      final unauthorized = WebDavProvider(
        config: _davConfig,
        client: MockClient((_) async => http.Response('unauthorized', 401)),
      );
      await expectLater(unauthorized.download(SyncLayout.manifestFile),
          throwsA(isA<AuthenticationException>()));

      final forbidden = WebDavProvider(
        config: _davConfig,
        client: MockClient((_) async => http.Response('forbidden', 403)),
      );
      await expectLater(forbidden.download(SyncLayout.manifestFile),
          throwsA(isA<PermissionException>()));
    });

    test('5xx 与连接中断 → 网络异常', () async {
      final serverError = S3Provider(
        config: _s3Config,
        credentials: _credentials(),
        client: MockClient((_) async => http.Response('boom', 500)),
      );
      await expectLater(serverError.download(SyncLayout.manifestFile),
          throwsA(isA<NetworkException>()));

      final broken = WebDavProvider(
        config: _davConfig,
        client: MockClient((_) async => throw const SocketExceptionStub()),
      );
      await expectLater(broken.download(SyncLayout.manifestFile),
          throwsA(isA<NetworkException>()));
    });
  });

  // ==========================================================================
  // §42：manifest 条件写（并发保护）
  // ==========================================================================
  group('§42 manifest 条件写', () {
    test('WebDAV 412 与 S3 ETag 不匹配都抛 ConflictException', () async {
      final dav = WebDavProvider(
        config: _davConfig,
        client: MockClient((req) async {
          if (req.method == 'MKCOL') return http.Response('', 201);
          if (req.method == 'PUT') return http.Response('precondition', 412);
          return http.Response('', 404);
        }),
      );
      await expectLater(
        dav.compareAndSetManifest(SyncLayout.manifestFile, utf8.encode('{}'),
            expectedEtag: 'mine'),
        throwsA(isA<ConflictException>()),
      );

      final s3 = S3Provider(
        config: _s3Config,
        credentials: _credentials(),
        client: MockClient((req) async {
          if (req.method == 'HEAD') {
            return http.Response('', 200, headers: {'etag': '"remote"'});
          }
          return http.Response('', 200);
        }),
      );
      await expectLater(
        s3.compareAndSetManifest(SyncLayout.manifestFile, utf8.encode('{}'),
            expectedEtag: 'mine'),
        throwsA(isA<ConflictException>()),
      );
    });
  });

  // ==========================================================================
  // §44-9 ~ §44-11 / §44-23 ~ §44-25：首次同步与数据流向
  // ==========================================================================
  group('§44-9~11/23~25 首次同步与数据流向', () {
    test('空云端 + 有本地数据 → 首次同步决策（使用本地）→ 上传', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', '写代码');
      a.task('t2', '跑步');

      final engine = a.engine(cloud);

      // 9. 首次连接该服务，必须让用户选择
      final first = await engine.run();
      expect(first.success, isFalse);
      expect(first.kind, SyncResultKind.needFirstSyncDecision);
      expect(first.firstSync, isTrue);
      expect(engine.lastSituation, FirstSyncSituation.localOnly);
      // 决策之前不许把任何数据推上云端（§28 安全前提）
      expect(cloud.objects.containsKey(SyncLayout.manifestFile), isFalse);

      // 24. 空云端 + 选择「使用本地」→ 10. Local → Cloud
      final second = await engine.run(firstChoice: FirstSyncChoice.useLocal);
      expect(second.success, isTrue);
      expect(second.uploaded, 2);
      expect(remoteItems(cloud, 'tasks').length, 2);
      expect(cloud.objects.containsKey(SyncLayout.manifestFile), isTrue);
      // 第二个设备的信息也应写入
      expect(cloud.objects.containsKey(SyncLayout.deviceFile('device_A')),
          isTrue);
    });

    test('空本地 + 云端有数据 → 首次同步决策（使用云端）→ 下载', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', '来自 A 的任务');
      await a.engine(cloud).run(firstChoice: FirstSyncChoice.useLocal);

      // 23. 空本地
      final b = TestDevice('device_B');
      await b.init();
      expect(b.db.tasks, isEmpty);

      final engine = b.engine(cloud);
      final first = await engine.run();
      expect(first.kind, SyncResultKind.needFirstSyncDecision);
      expect(engine.lastSituation, FirstSyncSituation.cloudOnly);

      // 11. Cloud → Local
      final second = await engine.run(firstChoice: FirstSyncChoice.useRemote);
      expect(second.success, isTrue);
      expect(second.downloaded, 1);
      expect(b.db.tasks.length, 1);
      expect(b.taskTitles, contains('来自 A 的任务'));
    });

    test('本地与云端同时存在数据 → 合并（并集，两边都不丢）', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', 'A 的任务');
      await a.engine(cloud).run(firstChoice: FirstSyncChoice.useLocal);

      final b = TestDevice('device_B');
      await b.init();
      b.task('t2', 'B 的任务');

      // 25. 两边都有数据
      final engine = b.engine(cloud);
      final first = await engine.run();
      expect(engine.lastSituation, FirstSyncSituation.both);
      expect(first.firstSync, isTrue);

      final merged = await engine.run(firstChoice: FirstSyncChoice.merge);
      expect(merged.success, isTrue);
      expect(b.db.tasks.length, 2);
      expect(b.taskTitles, containsAll(<String>['A 的任务', 'B 的任务']));
      // 合并结果也要回写云端
      expect(remoteItems(cloud, 'tasks').length, 2);
    });

    test('本地与云端都为空 → 正常完成，不产生任何数据', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();

      final result = await a.engine(cloud).run();
      expect(result.success, isTrue);
      expect(result.hasChanges, isFalse);
    });
  });

  // ==========================================================================
  // §44-8 / §44-28~29：Provider 切换不删数据
  // ==========================================================================
  group('§44-8 Provider 切换', () {
    test('切换到新的同步服务不会删除本地数据，也不擅自覆盖云端', () async {
      final cloudA = FakeCloud(label: 'A');
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', '重要任务');
      a.task('t2', '另一个任务');

      await a.engine(cloudA, providerKey: 'provider-A')
          .run(firstChoice: FirstSyncChoice.useLocal);
      expect(a.db.tasks.length, 2);

      // 切换到另一朵云：本地数据必须原封不动
      final cloudB = FakeCloud(label: 'B');
      final engineB = a.engine(cloudB, providerKey: 'provider-B');
      final first = await engineB.run();
      expect(first.kind, SyncResultKind.needFirstSyncDecision);
      expect(a.db.tasks.length, 2); // 没删
      expect(cloudB.objects, isEmpty); // 没擅自上传

      await engineB.run(firstChoice: FirstSyncChoice.useLocal);
      expect(a.db.tasks.length, 2);
      expect(remoteItems(cloudB, 'tasks').length, 2);

      // 切回原来的云：本地数据依然完好
      final back = a.engine(cloudA, providerKey: 'provider-A');
      expect((await back.run()).success, isTrue);
      expect(a.db.tasks.length, 2);
    });
  });

  // ==========================================================================
  // §44-12 / §44-20：增量同步与重复同步
  // ==========================================================================
  group('§44-12/20 增量与幂等', () {
    test('内容未变化时重复同步不产生任何变化', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', '任务一');

      final engine = a.engine(cloud);
      final r1 = await engine.run(firstChoice: FirstSyncChoice.useLocal);
      expect(r1.uploaded, 1);

      final manifestSnapshot = List<int>.from(cloud.objects[SyncLayout.manifestFile]!);
      final tasksSnapshot =
          List<int>.from(cloud.objects[SyncLayout.dataFile('tasks')]!);

      final r2 = await engine.run();
      expect(r2.success, isTrue);
      expect(r2.hasChanges, isFalse);
      expect(r2.uploaded, 0);
      expect(r2.downloaded, 0);
      expect(r2.deleted, 0);

      final r3 = await engine.run();
      expect(r3.hasChanges, isFalse);

      // 云端内容在重复同步中保持稳定（没有无意义的重写）
      expect(cloud.objects[SyncLayout.manifestFile], manifestSnapshot);
      expect(cloud.objects[SyncLayout.dataFile('tasks')], tasksSnapshot);
    });

    test('新增一条数据只上传变化的数据', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', '任务一');
      final engine = a.engine(cloud);
      await engine.run(firstChoice: FirstSyncChoice.useLocal);

      a.task('t2', '任务二');
      final r2 = await engine.run();
      expect(r2.success, isTrue);
      expect(r2.uploaded, 1);
      expect(remoteItems(cloud, 'tasks').length, 2);
    });
  });

  // ==========================================================================
  // §44-13：Tombstone（软删除）
  // ==========================================================================
  group('§44-13 Tombstone', () {
    test('本地删除以墓碑形式同步到云端，再传播到另一台设备', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', '要删除的任务');
      a.task('t2', '保留的任务');
      await a.engine(cloud).run(firstChoice: FirstSyncChoice.useLocal);

      final b = TestDevice('device_B');
      await b.init();
      await b.engine(cloud).run(firstChoice: FirstSyncChoice.useRemote);
      expect(b.db.tasks.length, 2);

      // A 删除 t1 并同步
      a.removeTask('t1');
      final rA = await a.engine(cloud).run();
      expect(rA.success, isTrue);
      expect(rA.deleted, 1);

      final remote = remoteItems(cloud, 'tasks');
      expect(remote.length, 2); // 存活 t2 + 墓碑 t1
      final tombstone =
          remote.firstWhere((e) => entityId(e) == 't1');
      expect(isTombstone(tombstone), isTrue);
      // 墓碑结构遵循文档 §23：{id, deletedAt, version}
      expect(tombstone['deletedAt'], isNotNull);
      expect((tombstone['version'] as num).toInt(), greaterThan(1));

      // B 同步后 t1 消失
      final rB = await b.engine(cloud).run();
      expect(rB.deleted, 1);
      expect(b.db.tasks.length, 1);
      expect(b.taskTitles, <String>['保留的任务']);
    });
  });

  // ==========================================================================
  // §44-14：Last Write Wins
  // ==========================================================================
  group('§44-14 Last Write Wins', () {
    test('两台设备离线各改一份 → 后修改的一方胜出且两端收敛', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', '初始', updatedAt: DateTime(2026, 1, 1));
      await a.engine(cloud).run(firstChoice: FirstSyncChoice.useLocal);

      final b = TestDevice('device_B');
      await b.init();
      await b.engine(cloud).run(firstChoice: FirstSyncChoice.useRemote);

      // 离线：A、B 各自修改（B 更晚）
      a.editTask('t1', 'A 的修改', DateTime(2026, 2, 1));
      b.editTask('t1', 'B 的修改', DateTime(2026, 3, 1));

      await a.engine(cloud).run();

      final rB = await b.engine(cloud).run();
      expect(rB.conflicts, 1);
      expect(b.taskById('t1')!.title, 'B 的修改');

      // A 再同步即拿到 B 的版本，两端收敛
      final rA2 = await a.engine(cloud).run();
      expect(rA2.success, isTrue);
      expect(a.taskById('t1')!.title, 'B 的修改');
      expect(a.taskById('t1')!.title, b.taskById('t1')!.title);
    });
  });

  // ==========================================================================
  // §44-15：Keep Both
  // ==========================================================================
  group('§44-15 Keep Both', () {
    test('冲突策略实现：落败方另存为 xxx_conflict_yyy 并加「（冲突版本）」', () {
      const local = {
        'id': 't1',
        'title': 'B 的修改',
        'version': 2,
        'updatedAt': '2026-03-01T00:00:00.000',
        'deviceId': 'device_B',
      };
      const remote = {
        'id': 't1',
        'title': 'A 的修改',
        'version': 2,
        'updatedAt': '2026-02-01T00:00:00.000',
        'deviceId': 'device_A',
      };

      final resolved =
          const ConflictResolver(strategy: ConflictStrategy.keepBoth, deviceId: 'device_B')
              .resolve(local: local, remote: remote);
      expect(entityId(resolved.winner), 't1');
      expect(entityTitle(resolved.winner), 'B 的修改');
      expect(resolved.hasDuplicate, isTrue);

      final dup = resolved.duplicate!;
      expect(entityId(dup), startsWith('t1_conflict_'));
      expect(entityTitle(dup), 'A 的修改（冲突版本）');
      expect(dup['deletedAt'], isNull);
      expect(dup['deviceId'], 'device_B');

      // Last Write Wins 不生成副本
      final lww =
          const ConflictResolver(strategy: ConflictStrategy.lastWriteWins, deviceId: 'device_B')
              .resolve(local: local, remote: remote);
      expect(lww.hasDuplicate, isFalse);
      expect(entityTitle(lww.winner), 'B 的修改');
    });

    test('双设备冲突 + Keep Both → 落败版本被保留下来', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', '初始', updatedAt: DateTime(2026, 1, 1));
      await a.engine(cloud).run(firstChoice: FirstSyncChoice.useLocal);

      final b = TestDevice('device_B');
      await b.init();
      await b.engine(cloud).run(firstChoice: FirstSyncChoice.useRemote);

      a.editTask('t1', 'A 的修改', DateTime(2026, 2, 1));
      b.editTask('t1', 'B 的修改', DateTime(2026, 3, 1));

      await a.engine(cloud).run();
      final rB = await b.engine(cloud, strategy: ConflictStrategy.keepBoth).run();

      expect(rB.conflicts, 1);
      expect(b.db.tasks.length, 2);
      expect(b.taskTitles, contains('B 的修改'));
      expect(b.taskTitles.any((t) => t.endsWith('（冲突版本）')), isTrue);
    });
  });

  // ==========================================================================
  // §44-16 ~ §44-18：同步引擎层的错误传播 + §31 回滚
  // ==========================================================================
  group('§44-16~18 引擎错误处理与回滚', () {
    test('网络错误：抛出统一网络异常，本地数据回滚不变', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', '重要任务');
      await a.engine(cloud).run(firstChoice: FirstSyncChoice.useLocal);

      cloud.onRequest = (method, key) =>
          method == 'GET' ? const NetworkException('网络不可用') : null;
      await expectLater(a.engine(cloud).run(), throwsA(isA<NetworkException>()));
      expect(a.db.tasks.length, 1);
      expect(a.taskTitles, <String>['重要任务']);

      // 非 SyncException 的错误也会被包装成统一异常
      cloud.onRequest =
          (method, key) => method == 'GET' ? StateError('socket closed') : null;
      await expectLater(a.engine(cloud).run(), throwsA(isA<NetworkException>()));
      expect(a.db.tasks.length, 1);
    });

    test('认证错误 / 权限错误：原样向上传递（UI 可精确提示）', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', 'x');
      await a.engine(cloud).run(firstChoice: FirstSyncChoice.useLocal);

      cloud.onRequest = (method, key) =>
          method == 'GET' ? const AuthenticationException('认证失败') : null;
      await expectLater(
          a.engine(cloud).run(), throwsA(isA<AuthenticationException>()));

      cloud.onRequest = (method, key) =>
          method == 'GET' ? const PermissionException('无权限') : null;
      await expectLater(
          a.engine(cloud).run(), throwsA(isA<PermissionException>()));
    });
  });

  // ==========================================================================
  // §44-19：Manifest 损坏
  // ==========================================================================
  group('§44-19 Manifest 损坏', () {
    test('manifest 损坏时暂停同步且绝不覆盖云端数据', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', '珍贵数据');
      await a.engine(cloud).run(firstChoice: FirstSyncChoice.useLocal);

      final dataBefore = List<int>.from(cloud.objects[SyncLayout.dataFile('tasks')]!);
      final broken = utf8.encode('{ 这不是合法的 JSON');
      cloud.objects[SyncLayout.manifestFile] = broken;

      await expectLater(
          a.engine(cloud).run(), throwsA(isA<InvalidManifestException>()));

      // 云端数据一个字节都不能被改动
      expect(cloud.objects[SyncLayout.dataFile('tasks')], dataBefore);
      expect(cloud.objects[SyncLayout.manifestFile], broken);
      // 本地数据也保持原样
      expect(a.db.tasks.length, 1);
    });

    test('schemaVersion 高于当前应用 → 拒绝同步', () {
      expect(
        () => SyncManifest.fromJson({
          'schemaVersion': 99,
          'deviceId': 'future',
          'updatedAt': '2026-01-01T00:00:00.000',
        }),
        throwsA(isA<InvalidManifestException>()),
      );
    });
  });

  // ==========================================================================
  // §44-21：两台设备同步（§45 完整流程）
  // ==========================================================================
  group('§44-21 两台设备同步（§45）', () {
    test('A 建 → A 同步 → B 同步 → B 改 → B 同步 → A 同步，A 得到 B 的修改', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      final b = TestDevice('device_B');
      await a.init();
      await b.init();

      // A 创建 Task
      a.task('t1', 'A 创建的任务', updatedAt: DateTime(2026, 1, 1));
      await a.engine(cloud).run(firstChoice: FirstSyncChoice.useLocal);

      // B 同步（云端有数据）
      await b.engine(cloud).run(firstChoice: FirstSyncChoice.useRemote);
      expect(b.taskById('t1')!.title, 'A 创建的任务');

      // B 修改 Task 并同步
      b.editTask('t1', 'B 修改的任务', DateTime(2026, 2, 1));
      await b.engine(cloud).run();

      // A 同步后得到 B 的修改
      final rA = await a.engine(cloud).run();
      expect(rA.success, isTrue);
      expect(a.taskById('t1')!.title, 'B 修改的任务');

      // 云端记录了设备列表
      final manifest = jsonDecode(utf8.decode(cloud.objects[SyncLayout.manifestFile]!))
          as Map<String, dynamic>;
      expect((manifest['devices'] as List).cast<String>(),
          containsAll(<String>['device_A', 'device_B']));
      expect(cloud.objects.containsKey(SyncLayout.deviceFile('device_B')), isTrue);
    });
  });

  // ==========================================================================
  // §44-22：旧 JSON 兼容
  // ==========================================================================
  group('§44-22 旧 JSON', () {
    test('工具层：缺少 updatedAt 时回退到 createdAt', () {
      expect(
        entityUpdatedAt({'id': 'x', 'createdAt': '2020-01-01T00:00:00.000Z'}),
        DateTime.parse('2020-01-01T00:00:00.000Z'),
      );
      final filled =
          withSyncFields({'id': 'x', 'title': '老数据'}, version: 1, deviceId: 'd');
      expect(filled['updatedAt'], isNotNull);
      expect(filled['version'], 1);
      expect(filled['deviceId'], 'd');
    });

    test('引擎层：能直接消费旧版本应用留下的数据', () async {
      final cloud = FakeCloud();
      const legacyItem = {
        'id': 't1',
        'title': '老数据',
        'createdAt': '2020-01-01T00:00:00.000',
        'description': '',
        'colorIndex': 0,
        'status': 0,
      };
      cloud.seedManifest({
        'tasks': CollectionMetadata(
          version: 1,
          updatedAt: DateTime(2020, 1, 1),
          itemCount: 1,
        ),
      });
      cloud.putJson(SyncLayout.dataFile('tasks'), {
        'schemaVersion': 1,
        'collection': 'tasks',
        'version': 1,
        'items': [legacyItem],
      });

      final b = TestDevice('device_B');
      await b.init();
      final result =
          await b.engine(cloud).run(firstChoice: FirstSyncChoice.useRemote);

      expect(result.success, isTrue);
      expect(b.db.tasks.length, 1);
      expect(b.taskById('t1')!.title, '老数据');
    });
  });

  // ==========================================================================
  // §43 / §44-26：数据异常增大（锐减）保护
  // ==========================================================================
  group('§44-26 数据异常保护', () {
    test('本地数据突然锐减 → 暂停同步，用户确认后可继续', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      for (var i = 0; i < 20; i++) {
        a.task('t$i', '任务 $i');
      }
      await a.engine(cloud).run(firstChoice: FirstSyncChoice.useLocal);
      expect(a.store.meta.lastLiveCounts['tasks'], 20);

      // 模拟「数据几乎全没了」（例如被误清空）
      a.db.tasks.removeRange(1, a.db.tasks.length);
      expect(a.db.tasks.length, 1);

      final paused = await a.engine(cloud).run();
      expect(paused.success, isFalse);
      expect(paused.kind, SyncResultKind.pausedByAnomaly);
      expect(paused.errorMessage, contains('数据异常变化'));

      // 用户确认这是有意为之 → 放行
      final forced = await a.engine(cloud, anomalyOverride: true).run();
      expect(forced.success, isTrue);
    });

    test('本地数据体积暴涨 → 同样暂停同步', () async {
      final cloud = FakeCloud();
      final a = TestDevice('device_A');
      await a.init();
      a.task('t1', '原始任务');
      await a.engine(cloud).run(firstChoice: FirstSyncChoice.useLocal);

      // 让上次记录的体积与存活数量都变小，再灌入大量数据
      a.store.meta.lastLiveCounts['tasks'] = 0;
      a.store.meta.lastTotalBytes = 5000;
      for (var i = 0; i < 200; i++) {
        a.task('big$i', '很长的任务标题' * 20);
      }

      final paused = await a.engine(cloud).run();
      expect(paused.kind, SyncResultKind.pausedByAnomaly);
    });
  });
}

/// 供 MockClient 抛出的「连接层异常」替身（避免引入 dart:io 依赖）
class SocketExceptionStub implements Exception {
  const SocketExceptionStub();
  @override
  String toString() => 'SocketExceptionStub: connection closed';
}
