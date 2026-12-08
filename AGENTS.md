# 项目协作约定

## 主题配色

除非用户明确要求调整主题色，设计稿和代码都沿用应用现有的主题色与颜色 token。布局优化和设计稿还原也遵循此约定，见[界面与交互规范](docs/product-spec/interface-guidelines.md#视觉原则与用图)。

## OpenPencil 设计交付

修改 `designs/main.op` 时，先看 [设计稿维护约定](DESIGN.md#设计稿维护约定)，优先复用 `01 公共组件`。

1. 保存最后一版 `designs/main.op`，在 `omni-code` 仓库根目录运行 `node scripts/check-openpencil-layout.mjs`。有报错就修正并重跑。再次修改总稿后，对最新文件重新检查。
2. 从同一版总稿导出受影响的代表画板，按 100% 核对图标、对齐和间距，随后更新对应预览。共用组件有变化时，覆盖使用它的代表页面、主题和窗口尺寸。
3. 交付时附上检查结果和预览。共用栏的几何检查和画板的实际导出都需要核对。

## 持久化

- Web 端持久化必须使用浏览器存储，不要使用 `path_provider` 的文件路径。
- 桌面端和移动端继续使用本地文件即可。
- 需要在刷新后保留的设置或鉴权状态，应通过 Web 专用 store 保存，不能只依赖 `AppSettingsController`。
- 新增持久化状态前，先判断是否需要单独的 Web 实现。

## 本地临时资料

临时测试、临时截图、同步与交接说明、交付和验收记录，统一放在仓库根目录的 `.local/` 下，不提交到 git。可以按用途分目录管理：

- `.local/tests/`：临时测试脚本和测试数据
- `.local/screenshots/`：临时截图和录屏
- `.local/sync/`：同步、交接和临时说明
- `.local/delivery/`：交付、验收和待确认事项记录

`.local/` 已在 `.gitignore` 中忽略。需要长期保留的内容，整理后移入 `docs/`、`test/` 或 `assets/` 等正式目录再提交。
