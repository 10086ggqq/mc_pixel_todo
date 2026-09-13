import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../../sync/conflict_resolver.dart';
import '../../sync/sync_config.dart';
import '../../sync/sync_engine.dart';
import '../../sync/sync_exception.dart';
import '../../sync/sync_manager.dart';
import '../../sync/sync_result.dart';
import '../../sync/sync_status.dart';

// ============ 云同步设置页（开发文档 §35 / §36 / §37） ============
//
// 视觉风格、配色、字体、交互全部沿用项目现有的像素风组件，
// 不引入任何新的视觉语言。

class CloudSyncPage extends StatefulWidget {
  const CloudSyncPage({super.key});

  @override
  State<CloudSyncPage> createState() => _CloudSyncPageState();
}

class _CloudSyncPageState extends State<CloudSyncPage> {
  final _endpoint = TextEditingController();
  final _bucket = TextEditingController();
  final _region = TextEditingController();
  final _s3BasePath = TextEditingController();
  final _davServer = TextEditingController();
  final _davUser = TextEditingController();
  final _davPassword = TextEditingController();
  final _davBasePath = TextEditingController();

  bool _obscurePassword = true;
  bool _testing = false;
  bool _syncing = false;
  String? _testMessage;
  bool _testOk = false;

  /// 在 initState 首次访问时绑定，dispose 中继续可用（不会触碰已失效的 context）
  late final SyncManager _sync = context.read<AppModel>().sync;

  @override
  void initState() {
    super.initState();
    final sync = _sync;
    final s3 = sync.s3Config;
    final dav = sync.webDavConfig;
    _endpoint.text = s3.endpoint;
    _bucket.text = s3.bucket;
    _region.text = s3.region;
    _s3BasePath.text = s3.basePath;
    _davServer.text = dav.serverUrl;
    _davUser.text = dav.username;
    _davPassword.text = dav.password;
    _davBasePath.text = dav.basePath;
    // 首次同步需要用户决策时由本页弹出选择框
    sync.firstSyncResolver = _resolveFirstSync;
  }

  @override
  void dispose() {
    _sync.firstSyncResolver = null;
    // 离开页面时把未提交的输入落盘，避免用户「填完就返回」而丢失配置
    _flush();
    for (final c in [
      _endpoint,
      _bucket,
      _region,
      _s3BasePath,
      _davServer,
      _davUser,
      _davPassword,
      _davBasePath,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------- 配置落盘

  Future<void> _flush() async {
    final sync = _sync;
    await sync.saveS3Config(sync.s3Config.copyWith(
      endpoint: _endpoint.text.trim(),
      bucket: _bucket.text.trim(),
      region: _region.text.trim(),
      basePath: _s3BasePath.text.trim(),
    ));
    await sync.saveWebDavConfig(sync.webDavConfig.copyWith(
      serverUrl: _davServer.text.trim(),
      username: _davUser.text.trim(),
      password: _davPassword.text,
      basePath: _davBasePath.text.trim(),
    ));
  }

  // ---------------------------------------------------------------- 交互

  Future<void> _testConnection() async {
    await _flush();
    if (!mounted) return;
    setState(() {
      _testing = true;
      _testMessage = null;
    });

    var ok = false;
    var message = '';
    try {
      await _sync.testConnection();
      ok = true;
      message = '✓ 连接成功';
    } on SyncException catch (e) {
      message = '✕ 连接失败：${e.message}';
    } catch (e) {
      message = '✕ 连接失败：${SyncException.wrap(e, action: '测试连接').message}';
    }

    if (!mounted) return;
    setState(() {
      _testing = false;
      _testOk = ok;
      _testMessage = message;
    });
    _toast(message);
  }

  Future<void> _syncNow() async {
    await _flush();
    if (!mounted) return;
    setState(() => _syncing = true);
    final result = await _sync.syncNow(userInitiated: true);
    if (!mounted) return;
    setState(() => _syncing = false);

    if (result.kind == SyncResultKind.pausedByAnomaly) {
      _toast('⚠ 已暂停同步，请先确认本地数据');
      return;
    }
    _toast(result.success ? '✅ ${result.summary}' : '⚠ ${result.errorMessage ?? '同步失败'}');
  }

  /// §28 首次同步：本地 / 云端 / 合并，绝不静默覆盖
  Future<FirstSyncChoice?> _resolveFirstSync(FirstSyncSituation situation) async {
    if (!mounted) return null;
    final message = switch (situation) {
      FirstSyncSituation.localOnly => '云端没有数据，是否上传本地数据？',
      FirstSyncSituation.cloudOnly => '云端已有数据，是否下载？',
      FirstSyncSituation.both => '检测到本地和云端都有数据，请选择处理方式。',
    };
    return showPixelDialog<FirstSyncChoice>(
      context: context,
      title: '首次同步',
      child: _FirstSyncDialog(message: message, situation: situation),
    );
  }

  /// §36 Provider 切换确认
  Future<void> _switchProvider(CloudProviderType type) async {
    final sync = _sync;
    if (sync.settings.activeProvider == type) return;
    final ok = await showPixelDialog<bool>(
      context: context,
      title: '切换同步服务',
      child: _ConfirmDialog(
        message: '确定切换同步服务吗？\n\n'
            '本地数据不会被删除。\n'
            '原云端数据也不会被删除。\n\n'
            '切换后需要对新的同步服务执行首次同步。',
        confirmLabel: '切换',
        danger: false,
      ),
    );
    if (ok != true) return;
    await sync.setActiveProvider(type);
    if (!mounted) return;
    _toast('已切换同步服务，请对新的服务执行首次同步');
  }

  Future<void> _editS3Credential() async {
    final sync = _sync;
    final result = await showPixelDialog<_CredentialResult>(
      context: context,
      title: '配置凭证',
      child: _S3CredentialDialog(
        initialAccessKeyId: sync.s3Config.accessKeyId,
        initialSecret: sync.s3Config.accessKeySecret,
        initialSessionToken: sync.s3Config.sessionToken ?? '',
        initialStsEndpoint: sync.s3Config.stsEndpoint,
        hasCredential: sync.hasS3Credential,
      ),
    );
    if (result == null) return;

    if (result.cleared) {
      await sync.clearS3Credentials();
      await sync.saveS3Config(sync.s3Config.copyWith(stsEndpoint: ''));
      if (!mounted) return;
      _toast('已清除凭证');
      return;
    }

    await sync.saveS3Credentials(
      accessKeyId: result.accessKeyId,
      accessKeySecret: result.secret,
      sessionToken: result.sessionToken.isEmpty ? null : result.sessionToken,
    );
    await sync.saveS3Config(
      sync.s3Config.copyWith(stsEndpoint: result.stsEndpoint),
    );
    if (!mounted) return;
    _toast('✅ 凭证已保存到系统安全存储');
  }

  Future<void> _clearSyncConfig() async {
    final ok = await showPixelDialog<bool>(
      context: context,
      title: '⚠ 清除同步配置',
      child: const _ConfirmDialog(
        message: '将清除当前同步服务的配置与已保存的密钥。\n\n'
            '本地数据不会被删除，云端数据也不会被删除。',
        confirmLabel: '确认清除',
        danger: true,
      ),
    );
    if (ok != true) return;
    await _sync.clearCurrentConfig();
    if (!mounted) return;
    setState(() {
      _endpoint.clear();
      _bucket.clear();
      _region.clear();
      _s3BasePath.text = 'mc_pixel_todo/';
      _davServer.clear();
      _davUser.clear();
      _davPassword.clear();
      _davBasePath.text = '/mc_pixel_todo';
      _testMessage = null;
    });
    _toast('✅ 已清除同步配置');
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------------------------------------------------------------- 构建

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final sync = app.sync;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    final isS3 = sync.settings.activeProvider == CloudProviderType.s3;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Row(
                children: [
                  PixelButton(
                    label: '返回',
                    materialIcon: Icons.arrow_back,
                    fontSize: 9,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 12),
                  Text('云同步', style: pixelFont(size: 14)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // ---------- 云同步状态 ----------
                  const SectionTitle('云同步'),
                  _buildStatusCard(sync, isDark, sub),
                  const SizedBox(height: 16),

                  // ---------- 同步服务 ----------
                  const SectionTitle('同步服务'),
                  _buildProviderCard(sync, isDark, sub, isS3),
                  const SizedBox(height: 16),

                  // ---------- 阿里云 OSS / S3 ----------
                  const SectionTitle('阿里云 OSS / S3'),
                  _buildS3Card(sync, isDark, sub),
                  const SizedBox(height: 16),

                  // ---------- WebDAV ----------
                  const SectionTitle('WebDAV'),
                  _buildWebDavCard(sync, isDark, sub),
                  const SizedBox(height: 16),

                  // ---------- 自动同步 ----------
                  const SectionTitle('自动同步'),
                  _buildAutoSyncCard(sync, isDark, sub),
                  const SizedBox(height: 16),

                  // ---------- 冲突处理 ----------
                  const SectionTitle('冲突处理'),
                  _buildConflictCard(sync, isDark, sub),
                  const SizedBox(height: 16),

                  // ---------- 同步统计 ----------
                  const SectionTitle('同步统计'),
                  _buildStatsCard(sync, isDark),
                  const SizedBox(height: 16),

                  // ---------- 清除配置 ----------
                  PixelCard(
                    borderColor: McPalette.danger,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '清除只影响本机的同步配置与密钥，不会删除本地数据，'
                          '也不会删除云端数据。',
                          style: bodyFont(size: 11, color: sub),
                        ),
                        const SizedBox(height: 12),
                        PixelButton(
                          label: '清除当前同步配置',
                          color: McPalette.danger,
                          fontSize: 10,
                          onPressed: _clearSyncConfig,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- 状态卡 ----------

  Widget _buildStatusCard(SyncManager sync, bool isDark, Color sub) {
    final (label, color) = switch (sync.status) {
      SyncStatus.idle => ('○ 未同步', sub),
      SyncStatus.syncing => ('⟳ 同步中…', McPalette.accent),
      SyncStatus.success => ('✓ 已同步', McPalette.grass),
      SyncStatus.failed => ('✕ 同步失败', McPalette.danger),
      SyncStatus.conflict => ('! 待确认', McPalette.lavaOrange),
    };
    final last = sync.lastSyncAt;
    final result = sync.lastResult;
    final anomalyPaused = result?.kind == SyncResultKind.pausedByAnomaly;

    return PixelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('状态：', style: bodyFont(size: 13)),
              const SizedBox(width: 6),
              PixelTag(label, color),
              const Spacer(),
              if (sync.secureStorageFallback)
                PixelTag('系统安全存储不可用', McPalette.lavaOrange),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '最后同步：${last == null ? '尚未同步' : DateFormat('yyyy-MM-dd HH:mm').format(last)}',
            style: bodyFont(size: 12, color: sub),
          ),
          if (result != null && !result.success && result.errorMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              result.errorMessage!,
              style: bodyFont(
                size: 12,
                color: anomalyPaused ? McPalette.lavaOrange : McPalette.danger,
                height: 1.6,
              ),
            ),
          ],
          if (sync.lastResult?.details.isNotEmpty ?? false) ...[
            const SizedBox(height: 8),
            for (final line in sync.lastResult!.details.take(4))
              Text('· $line', style: bodyFont(size: 11, color: sub)),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              PixelButton(
                label: _syncing || sync.syncing ? '同步中…' : '立即同步',
                pixelIcon: PxIcon.cloud,
                fontSize: 10,
                onPressed: (_syncing || sync.syncing || !sync.isConfigured)
                    ? null
                    : _syncNow,
              ),
              if (anomalyPaused)
                PixelButton(
                  label: '确认继续同步',
                  fontSize: 10,
                  color: McPalette.danger,
                  onPressed: () {
                    sync.acknowledgeAnomaly();
                    _syncNow();
                  },
                ),
            ],
          ),
          if (!sync.isConfigured) ...[
            const SizedBox(height: 8),
            Text('尚未完成配置，填好下方信息后即可同步。',
                style: bodyFont(size: 11, color: sub)),
          ],
        ],
      ),
    );
  }

  // ---------- 同步服务 ----------

  Widget _buildProviderCard(
      SyncManager sync, bool isDark, Color sub, bool isS3) {
    return PixelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final type in CloudProviderType.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _SelectRow(
                label: type.label,
                selected: sync.settings.activeProvider == type,
                onTap: () => _switchProvider(type),
              ),
            ),
          PixelDivider(),
          const SizedBox(height: 10),
          Text(
            '切换同步服务不会自动删除原服务中的数据。',
            style: bodyFont(size: 11, color: McPalette.lavaOrange, height: 1.5),
          ),
          const SizedBox(height: 4),
          Text(
            sync.settings.activeProvider.switchHint,
            style: bodyFont(size: 11, color: sub, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ---------- S3 ----------

  Widget _buildS3Card(SyncManager sync, bool isDark, Color sub) {
    final credentialText = sync.hasS3Credential ? '已配置' : '未配置';
    return PixelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PixelField(
            label: 'Endpoint',
            controller: _endpoint,
            hint: 'https://oss-cn-hangzhou.aliyuncs.com',
          ),
          _PixelField(
            label: 'Bucket',
            controller: _bucket,
            hint: 'mc-pixel-todo',
          ),
          _PixelField(
            label: 'Region',
            controller: _region,
            hint: 'cn-hangzhou（留空自动识别）',
          ),
          _PixelField(
            label: '远程目录',
            controller: _s3BasePath,
            hint: 'mc_pixel_todo/',
            last: true,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text('认证：', style: bodyFont(size: 12, color: sub)),
              Text(credentialText,
                  style: bodyFont(size: 12, weight: FontWeight.bold)),
            ],
          ),
          if (kIsWeb) ...[
            const SizedBox(height: 8),
            Text(
              'Web 端建议使用 STS 临时凭证，不建议使用长期 AccessKey。',
              style: bodyFont(size: 11, color: McPalette.lavaOrange, height: 1.5),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              PixelButton(
                label: '配置凭证',
                materialIcon: Icons.key,
                fontSize: 10,
                onPressed: _editS3Credential,
              ),
              PixelButton(
                label: _testing ? '测试中…' : '测试连接',
                materialIcon: Icons.wifi_tethering,
                fontSize: 10,
                color: isDark ? McPalette.deepslateLight : McPalette.accent,
                onPressed: _testing ? null : _testConnection,
              ),
            ],
          ),
          if (_testMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              _testMessage!,
              style: bodyFont(
                size: 12,
                color: _testOk ? McPalette.grass : McPalette.danger,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------- WebDAV ----------

  Widget _buildWebDavCard(SyncManager sync, bool isDark, Color sub) {
    return PixelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PixelField(
            label: '服务器地址',
            controller: _davServer,
            hint: 'https://dav.jianguoyun.com/dav',
          ),
          _PixelField(
            label: '用户名',
            controller: _davUser,
            hint: '登录用户名',
          ),
          _PixelField(
            label: '密码',
            controller: _davPassword,
            hint: '登录密码',
            obscure: _obscurePassword,
            suffix: IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility_off : Icons.visibility,
                size: 18,
                color: sub,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
          _PixelField(
            label: '远程目录',
            controller: _davBasePath,
            hint: '/mc_pixel_todo',
            last: true,
          ),
          const SizedBox(height: 6),
          Text(
            '密码保存在系统安全存储中，不会写入普通配置文件。',
            style: bodyFont(size: 11, color: sub, height: 1.5),
          ),
          const SizedBox(height: 12),
          PixelButton(
            label: _testing ? '测试中…' : '测试连接',
            materialIcon: Icons.wifi_tethering,
            fontSize: 10,
            color: isDark ? McPalette.deepslateLight : McPalette.accent,
            onPressed: _testing ? null : _testConnection,
          ),
          if (_testMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              _testMessage!,
              style: bodyFont(
                size: 12,
                color: _testOk ? McPalette.grass : McPalette.danger,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------- 自动同步 ----------

  Widget _buildAutoSyncCard(SyncManager sync, bool isDark, Color sub) {
    return PixelCard(
      child: Column(
        children: [
          _SwitchRow(
            title: '启动时同步',
            subtitle: '打开 App 后自动同步一次',
            value: sync.settings.autoSyncOnStart,
            onChanged: (v) => sync.setAutoSync(onStart: v),
          ),
          const PixelDivider(),
          _SwitchRow(
            title: '修改后同步',
            subtitle: '数据变化后等待 4 秒自动同步',
            value: sync.settings.autoSyncOnChange,
            onChanged: (v) => sync.setAutoSync(onChange: v),
          ),
        ],
      ),
    );
  }

  // ---------- 冲突处理 ----------

  Widget _buildConflictCard(SyncManager sync, bool isDark, Color sub) {
    return PixelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final strategy in ConflictStrategy.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _SelectRow(
                label: strategy.label,
                selected: sync.settings.conflictStrategy == strategy,
                onTap: () => sync.setConflictStrategy(strategy),
              ),
            ),
          PixelDivider(),
          const SizedBox(height: 10),
          Text(
            '使用最新版本：按 版本号 → 修改时间 → 设备号 依次比较，结果稳定。\n'
            '保留两个版本：落败的一方会另存为「xxx（冲突版本）」，不会覆盖原任务。',
            style: bodyFont(size: 11, color: sub, height: 1.6),
          ),
        ],
      ),
    );
  }

  // ---------- 统计 ----------

  Widget _buildStatsCard(SyncManager sync, bool isDark) {
    final stats = sync.stats;
    final bytes = MediaQuery.of(context).size.width;
    final cols = (bytes ~/ 190).clamp(2, 4).toInt();
    return GridView.count(
      crossAxisCount: cols,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 2.1,
      children: [
        StatChip(label: '上传', value: '${stats.uploaded}'),
        StatChip(
          label: '下载',
          value: '${stats.downloaded}',
          valueColor: McPalette.grass,
        ),
        StatChip(
          label: '删除',
          value: '${stats.deleted}',
          valueColor: isDark ? McPalette.lavaOrange : McPalette.dirt,
        ),
        StatChip(
          label: '冲突',
          value: '${stats.conflicts}',
          valueColor: McPalette.danger,
        ),
      ],
    );
  }
}

// ================================================================ 局部组件

/// 单选行（同步服务 / 冲突策略）
class _SelectRow extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SelectRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? McPalette.deepslateLight : McPalette.stoneDark;
    final fill = selected
        ? (isDark ? McPalette.lavaOrange : McPalette.grass)
        : Colors.transparent;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: fill,
              border: Border.all(color: border, width: 2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: bodyFont(
                size: 13,
                weight: selected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 开关行
class _SwitchRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: bodyFont(size: 14, weight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(subtitle, style: bodyFont(size: 11, color: sub)),
              ],
            ),
          ),
          Switch(
            value: value,
            activeColor: McPalette.grass,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

/// 带标签的像素风输入框
class _PixelField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final bool last;
  final Widget? suffix;

  const _PixelField({
    required this.label,
    required this.controller,
    required this.hint,
    this.obscure = false,
    this.last = false,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: bodyFont(size: 11, color: sub)),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            obscureText: obscure,
            style: bodyFont(size: 13),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: bodyFont(size: 12, color: sub),
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              suffixIcon: suffix,
            ),
          ),
        ],
      ),
    );
  }
}

/// 首次同步选择框（§28）
class _FirstSyncDialog extends StatelessWidget {
  final String message;
  final FirstSyncSituation situation;

  const _FirstSyncDialog({required this.message, required this.situation});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    final cancel = isDark ? McPalette.deepslateLight : McPalette.stone;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message, style: bodyFont(size: 13, height: 1.6)),
          const SizedBox(height: 12),
          Text(
            situation == FirstSyncSituation.localOnly
                ? '上传后，云端将保存一份与本地一致的副本。'
                : situation == FirstSyncSituation.cloudOnly
                    ? '下载后，本地将变成与云端一致的数据。'
                    : '合并会按「最新版本优先」逐条比对，两条都有改动时保留较新的那条。',
            style: bodyFont(size: 11, color: sub, height: 1.6),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 10,
            runSpacing: 10,
            children: [
              PixelButton(
                label: '取消',
                fontSize: 9,
                color: cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
              if (situation != FirstSyncSituation.cloudOnly)
                PixelButton(
                  label: '使用本地',
                  fontSize: 9,
                  color: McPalette.dirt,
                  onPressed: () =>
                      Navigator.of(context).pop(FirstSyncChoice.useLocal),
                ),
              if (situation != FirstSyncSituation.localOnly)
                PixelButton(
                  label: '使用云端',
                  fontSize: 9,
                  color: McPalette.accent,
                  onPressed: () =>
                      Navigator.of(context).pop(FirstSyncChoice.useRemote),
                ),
              PixelButton(
                label: '合并',
                fontSize: 9,
                onPressed: () =>
                    Navigator.of(context).pop(FirstSyncChoice.merge),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// S3 / OSS 凭证配置框（密钥不落普通存储，§16 / §17）
class _S3CredentialDialog extends StatefulWidget {
  final String initialAccessKeyId;
  final String initialSecret;
  final String initialSessionToken;
  final String initialStsEndpoint;
  final bool hasCredential;

  const _S3CredentialDialog({
    required this.initialAccessKeyId,
    required this.initialSecret,
    required this.initialSessionToken,
    required this.initialStsEndpoint,
    required this.hasCredential,
  });

  @override
  State<_S3CredentialDialog> createState() => _S3CredentialDialogState();
}

class _S3CredentialDialogState extends State<_S3CredentialDialog> {
  late final TextEditingController _keyId;
  late final TextEditingController _secret;
  late final TextEditingController _token;
  late final TextEditingController _sts;

  @override
  void initState() {
    super.initState();
    _keyId = TextEditingController(text: widget.initialAccessKeyId);
    _secret = TextEditingController(text: widget.initialSecret);
    _token = TextEditingController(text: widget.initialSessionToken);
    _sts = TextEditingController(text: widget.initialStsEndpoint);
  }

  @override
  void dispose() {
    _keyId.dispose();
    _secret.dispose();
    _token.dispose();
    _sts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    final cancel = isDark ? McPalette.deepslateLight : McPalette.stone;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '凭证保存在系统安全存储（Keystore / DPAPI / WebCrypto）中，'
            '不会写入 SharedPreferences，也不会出现在导出的 JSON 里。',
            style: bodyFont(size: 11, color: sub, height: 1.6),
          ),
          const SizedBox(height: 14),
          _PixelField(
            label: 'AccessKey ID',
            controller: _keyId,
            hint: 'LTAI...',
          ),
          _PixelField(
            label: 'AccessKey Secret',
            controller: _secret,
            hint: '仅本机保存',
            obscure: true,
          ),
          _PixelField(
            label: 'STS 临时凭证接口（可选）',
            controller: _sts,
            hint: 'https://your-server.com/sts',
          ),
          _PixelField(
            label: 'Session Token（可选，STS 时才有）',
            controller: _token,
            hint: '临时凭证令牌',
            obscure: true,
            last: true,
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 10,
            runSpacing: 10,
            children: [
              PixelButton(
                label: '取消',
                fontSize: 9,
                color: cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
              if (widget.hasCredential)
                PixelButton(
                  label: '清除凭证',
                  fontSize: 9,
                  color: McPalette.danger,
                  onPressed: () => Navigator.of(context).pop(
                    const _CredentialResult.cleared(),
                  ),
                ),
              PixelButton(
                label: '保存',
                fontSize: 9,
                onPressed: () => Navigator.of(context).pop(
                  _CredentialResult(
                    accessKeyId: _keyId.text.trim(),
                    secret: _secret.text.trim(),
                    sessionToken: _token.text.trim(),
                    stsEndpoint: _sts.text.trim(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CredentialResult {
  final String accessKeyId;
  final String secret;
  final String sessionToken;
  final String stsEndpoint;
  final bool cleared;

  const _CredentialResult({
    required this.accessKeyId,
    required this.secret,
    required this.sessionToken,
    required this.stsEndpoint,
  }) : cleared = false;

  const _CredentialResult.cleared()
      : accessKeyId = '',
        secret = '',
        sessionToken = '',
        stsEndpoint = '',
        cleared = true;
}

/// 通用确认框
class _ConfirmDialog extends StatelessWidget {
  final String message;
  final String confirmLabel;
  final bool danger;

  const _ConfirmDialog({
    required this.message,
    required this.confirmLabel,
    required this.danger,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message, style: bodyFont(size: 13, height: 1.6)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              PixelButton(
                label: '取消',
                fontSize: 9,
                color: isDark ? McPalette.deepslateLight : McPalette.stone,
                onPressed: () => Navigator.of(context).pop(false),
              ),
              const SizedBox(width: 10),
              PixelButton(
                label: confirmLabel,
                fontSize: 9,
                color: danger ? McPalette.danger : McPalette.grass,
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
