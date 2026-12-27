# 贡献指南 · Contributing to Hajimi

感谢你对 **哈气机（Hajimi）** 的关注与支持！欢迎任何形式的贡献，包括 Bug 修复、新功能提案、UI/UX 优化、无障碍改进以及文档完善。

## 如何参与

1. **Fork** 本仓库并克隆到本地：
   ```bash
   git clone https://github.com/<你的用户名>/Hajimi.git
   cd Hajimi
   ```
2. 创建功能或修复分支：
   ```bash
   git checkout -b feat/your-feature-name
   ```
3. 在 DevEco Studio 中配置你自己的本地自动签名（请勿将包含 `.p12 / .cer / .p7b` 路径或密码的 `build-profile.json5` 提交到 Git！）。
4. 完成开发与真机/模拟器自测，确保 `hvigorw assembleHap` 编译零报错。
5. 提交规范的 Commit（推荐 [Conventional Commits](https://www.conventionalcommits.org/)：`feat:` / `fix:` / `refactor:` / `docs:` / `style:`），推送分支并发起 Pull Request。

## 代码与设计约定

- **ArkUI V2 规范**：统一使用 `@ComponentV2`、`@ObservedV2`、`@Trace`、`@Computed`、`@Monitor`，遵守 ArkTS 严格类型检查。
- **双态主题适配**：所有颜色优先使用 `$r('app.color.*')` 语义 Token，保证浅色雪域与深色暗夜模式下的高对比可读性。
- **音频引擎约束**：保持原生 `SoundPool` + 离线 WAV 烘焙的低延迟架构，避免在主线程执行重型实时音频混音。
- **隐私与签名安全**：严禁提交个人签名配置、证书文件或用户隐私日志。
