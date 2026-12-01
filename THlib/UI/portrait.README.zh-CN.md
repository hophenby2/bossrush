# 三端竖屏

Mac、Windows 在“其他设置 → 画面 → 竖屏模式”中开启，默认关闭，选择随设置保存。Windows 交换当前窗口的宽高并使用竖屏窗口，关闭后还原之前的横屏尺寸和全屏选择；Mac 使用原生窗口接口。两端都会按桌面工作区限制竖屏窗口尺寸。

三端共用 `THlib/UI/portrait.lua` 的菜单、场地、HUD 和触区排版，以及 `THlib/lib/display.lua` 的尺寸更新。安卓保留 `android/portrait.lua`、`android/display.lua` 旧入口与 `androidPortrait` 设置，默认值不变；桌面使用独立的 `desktopPortrait` 设置。

Windows 在 `launch.lua` 载入桌面适配，窗口切换仍走 `launcher.lua` 的 `ChangeVideoMode2`。Mac 在共用启动链载入适配，`MacSetPortrait` 调整实际客户区；窗口访问由真正的 Mac GLView 实现提供，避免其他平台头文件的成员布局影响窗口指针。Retina尺寸通知读取帧缓冲像素，只更新显示映射，不再次调整窗口，防止点坐标/像素混用导致递归缩小。新增原生接口需要重新构建 Mac 引擎。

桌面保持键盘战斗操作，竖屏菜单鼠标使用与绘制相同的触区变换。Mac 的 F8 触屏预览仍可使用。尺寸切换保留世界对象、回收边界与镜头参数；手机专用的低速/Bomb按钮布局编辑入口仍放在安卓触控设置中。

`tools/check_desktop_portrait.lua` 覆盖 Windows 窗口切换、默认关闭、鼠标动作不穿透/不重复及 Mac 回调接入；`tools/check_android_display.lua` 覆盖共用显示映射；`macos/lua/desktop_portrait_test.lua` 在隔离存档下运行真实 Mac 窗口切换、设置保存与挑战模式词条绘制。
