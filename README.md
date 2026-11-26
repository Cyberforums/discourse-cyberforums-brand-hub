# discourse-cyberforums-brand-hub

赛博论坛（`meta.cyberforums.com` / Discourse `2026.11`）官方 Git 托管产品板块品牌化主题组件。

## 设计原则

- **声明式单一真源**：所有板块品牌色、徽标、一句话定位与 4 个快捷入口均由 `linuxjoy/configs/cyberforums-product-matrix.yml` 经 `scripts/generate-settings-json.py` 自动生成并写入 `settings.yml`，杜绝后台手写 CSS 热修与多端漂移。
- **克制工业风（遵守 `taste-and-old-boards.md`）**：顶部 `2px` 品牌色细线 + 发丝线边框 + 零厚重阴影 + 中文严格 `400` 字重；浅/深色自动跟随 Discourse 原生主题变量。
- **零全局污染与零回归**：全部样式收敛在 `.cf-brand-hub*` 命名空间，命中品牌板块时按开关优雅隐藏旧版 `Category Banners`（避免双顶栏叠加），不影响楼主标识、楼层号、管理员蓝名、页脚及 16 站 `forum-embed` / `product-comments`。

## 同步与验证

```bash
# 从真源 YAML 同步更新 settings.yml
python3 scripts/generate-settings-json.py --write

# 运行全套结构、样式作用域、字重与漂移校验
node tests/validate.mjs
```
