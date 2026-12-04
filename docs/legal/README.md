# 法务文本（治愈空间）

两份 Markdown 是唯一源文件：App 内随包渲染（`entry/src/main/resources/rawfile/legal/`），公开页也由它们生成。

公开地址（2026-12-01 起自托管，与 App 内同一份正文）：

- 隐私政策：<https://auth.zhongbei.tech/legal/cozyspace/privacy>
- 用户协议：<https://auth.zhongbei.tech/legal/cozyspace/terms>

改文案流程：改本目录 → 复制到 `entry/src/main/resources/rawfile/legal/`（文件名不变）→ 重新构建；再跑仓库根目录 `scripts/legal-site/deploy.sh` 更新公开页（URL 不变）。文件名与 App 内一致（`privacy-policy.md` / `terms-of-service.md`）。
