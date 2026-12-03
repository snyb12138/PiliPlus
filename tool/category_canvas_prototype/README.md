# 分类树只读原型

独立 Flutter package（Flutter 3.47.9 / GraphView 1.5.1）。仅使用 3 个演示 UP 主和 10 个分类节点，不接真实分类存储、编辑、撤销、账号或网络接口，主应用依赖不变。

Android 测试包由 `Category Canvas – Android Preview` 工作流在测试分支构建。产物为 arm64 debug APK，包名 `io.github.snyb12138.category_canvas_prototype`，可与 PiliPlus 并装，启动即进入只读原型；不应覆盖原有应用。

在本目录执行：

```sh
flutter pub get
dart test/camera_cases.dart
flutter test
```

若需启动独立界面，可先执行 `flutter create --platforms=web --project-name category_canvas_prototype .`，再运行 `flutter run -d chrome`。生成的平台目录不作为原型改动提交。

| 验证 | 操作 |
| --- | --- |
| 手势隔离 | 先用默认占位画布放大、平移、双指缩放，再切到 GraphView 重复。两者只有一个外层 InteractiveViewer；GraphView 用普通构造器。 |
| 折叠与稳定位置 | 折叠「技术」，画布尺寸、矩阵和其他分支的位置不应改变。轻触节点仍可折叠。 |
| 按 UID 定位 | 先折叠「开发」及「技术」，再分别点击一级、二级、三级演示 UP 主。定位先展开祖先，等布局后再读取场景坐标。 |
| 横竖屏 | 切换方向时查看日志中的新视口、最小比例和有限平移边界。 |
| 性能 | 用真机 profile 模式实际测帧耗时和内存；Widget 测试不代表性能验收。 |

最小比例以全展开画布适配当前视口，最大比例为 2×。拖动边界包括手势松开后的惯性。「查看全图」展开分支并恢复概览，普通缩放不改变折叠状态。

此分支由上一轮原型源码重建。纯 Dart 相机用例可独立运行；Flutter Widget 测试和真机性能尚未验证。
