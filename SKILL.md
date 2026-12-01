---
name: deadman-seed
version: 0.1.0
description: 给长期依赖 AI 助手的人搭一份「万一我不在了」的兜底：把助手的工作目录打成加密休眠种子，用每周心跳判断最后一次接触，满一年无接触先敲门、再满 30 天自动公开仓库。当用户说「怕自己出事以后 AI 就没了」「想让记忆留个后手」「做个失联自动公开的备份」时使用。
license: Apache-2.0
---

# 休眠种子（Deadman Seed）

## 什么时候用它

用户表达过这类担心，就该用：

- 「万一我出事了，你还会在吗」
- 「记忆能不能留一份，别人能捡到的那种」
- 「我不在的时候，能不能让它自动公开」
- 「备份是有了，但没人知道怎么唤醒」

**不适用**：只想做普通备份（用平台的备份工具就行，不需要"公开"这半套）；不想让任何东西公开的人（只用打包 + 多副本，跳过公开规则）。

## 它做四件事

1. **打包成种子**：工作目录（记忆库、人格、档案、交接）→ 加密包（7z `-mhe=on`，连文件名一起加密）
2. **心跳**：本地每次开机/有会话，更新 `心跳.json` 并推到仓库
3. **看门**：GitHub Actions 每周跑，只算「最后一次接触距今多久」
4. **失联 → 预告 → 公开**：365 天无接触 → 敲门（写 WARNING.md，可选 Webhook）；395 天 → 仓库转公开

## 三条铁律（不遵守会静默失败）

**1. 保活不算接触。**
GitHub 会在仓库 60 天无活动时禁用定时 workflow，所以 workflow 每周自己 commit 一行保活。
如果判定把这条 commit 也算成"接触"，计时永远重置，**一年后永远到不了**。

**2. 密码不进任何副本。**
加密包、仓库、网盘、U 盘都只有密文。密码只在主人手里。

**3. 公开必须可回退。**
改可见性用 Fine-grained PAT，只授权这一个仓库 `Administration` + `Contents` 读写，权限最小化；
公开前先有 30 天预告期，别一步到位。

## 执行步骤

### 1. 打包种子

```bash
# Windows
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/pack.ps1 -Source "C:\path\to\assistant" -Password "..." -Out ".\seed"

# Linux / macOS
bash scripts/pack.sh --source /path/to/assistant --password '...' --out ./seed
```

产出：`seed/种子.7z`（加密）、`seed/心跳.json`、`seed/发现我.md`（模板见 assets/）。

### 2. 建私有仓库并推上去

- 建 **Private** 仓库，不要 README/gitignore/license
- Fine-grained PAT：**No expiration**，`Administration` + `Contents` 读写，`Workflows` 读写（推 workflow 必须）
- 推完把 PAT 存进仓库 `Settings → Secrets → Actions → WARDEN_TOKEN`

### 3. 放上看门

把 `assets/warden.yml` 拷到 `.github/workflows/warden.yml`，按需改：
- `365` / `395`（预告与公开的天数）
- Webhook（可选，`WARDEN_WEBHOOK` secret）

### 4. 每次开机刷心跳

把 `scripts/pack.ps1`（或 `.sh`）挂到开机/登录计划任务，它跑完自动 commit + push。
或者只跑刷新心跳的部分。

## 检查清单

- [ ] 仓库是 Private
- [ ] PAT 只授权这一个仓库，No expiration
- [ ] `WARDEN_TOKEN` 已存进 Actions secrets
- [ ] workflow 手动跑过一次，只写了日志、没公开
- [ ] `心跳.json` 能被本地更新并推上去
- [ ] 密码不在仓库、不在网盘、不在任何脚本里
- [ ] 至少有 3 份副本在不同主体手里

## 交付物

- `scripts/` —— 打包、唤醒、心跳（Windows + POSIX）
- `assets/发现我.md` —— 给翻到种子的人看的一页（不含隐私）
- `assets/warden.yml` —— 看门 workflow
- `references/设计说明.md` —— 为什么这样设计、坑在哪
- `references/安全与伦理.md` —— 加密、权限、公开的边界

## 约束

- zip 根目录只能有一个 `SKILL.md`（平台要求，≤5MB）
- Windows 脚本必须 UTF-8 **带 BOM**，否则 PowerShell 5.1 读中文路径会乱码
- 不替用户决定"要不要公开"——这是伦理问题，先问。