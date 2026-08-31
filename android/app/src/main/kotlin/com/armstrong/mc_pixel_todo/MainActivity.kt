package com.armstrong.mc_pixel_todo

import io.flutter.embedding.android.FlutterActivity

class MainActivity: FlutterActivity() {

    override fun onResume() {
        super.onResume()
        // 回到应用时刷新桌面小组件
        QuadrantWidgetProvider.refresh(this)
    }

    override fun onPause() {
        super.onPause()
        // 离开应用（数据已落盘）时刷新桌面小组件
        QuadrantWidgetProvider.refresh(this)
    }
}
