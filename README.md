# Astrolime

[![Release](https://img.shields.io/github/v/release/Astrokoala-Studio/astrolime?label=Release)](https://github.com/Astrokoala-Studio/astrolime/releases/latest)
[![Build](https://img.shields.io/github/actions/workflow/status/Astrokoala-Studio/astrolime/build.yml?branch=main&label=CI)](https://github.com/Astrokoala-Studio/astrolime/actions/workflows/build.yml)
[![HarmonyOS](https://img.shields.io/badge/HarmonyOS-API%2026%20(2in1)-0A84FF)](https://developer.huawei.com)
[![License: MITNC-1.0](https://img.shields.io/badge/License-MITNC--1.0-8A2BE2)](LICENSE)

**专为华为 MateBook Fold 及鸿蒙二合一电脑（`2in1`）平板触控模式打造的液态玻璃悬浮语音输入法。**

- 包名：`com.astrolime.harmony`
- 版本：`1.0.0`
- 适用设备：HarmonyOS `2in1`（API 26+，已在 MateBook Fold 实机验证）

---

## 为什么做 Astrolime？

把 **MateBook Fold** 展开或折成平板模式、拿掉外接实体键盘后，日常打字、发消息、写备注或给 AI 提需求时，原生体验有三个明显痛点：

1. **系统全屏屏幕键盘太大、打字累**：在 18 寸大屏或分屏场景下，传统 26 键虚拟键盘直接占掉半个屏幕，双手握持或单手点击非常别扭。
2. **系统自带语音输入不好用**：缺乏面向触控平板模式的极简悬浮语音闭环，端侧识别与自定义云端高精模型（OpenAI Whisper / Faster-Whisper / Groq）之间难以自由切换，也无法顺手微调识别结果。
3. **缺少随手编辑微操**：说完一句话发现多了一个词、想顺手复制/粘贴一段文字、或者临时需要切回普通键盘打一个密码/符号时，不得不反复切换、点按细小的系统按钮。

**Astrolime** 就是为了解决这三件事而生的：

> 仅在需要时于光标左下方优雅浮现一颗 **520×130 vp 的原生液态玻璃胶囊**——按住说话、上滑取消、轻点或左滑智能按字删除（不松手右滑立即撤销恢复）、随手复制粘贴、动态发送/换行，以及**一键直切回你预设的小艺输入法**。

---

## 界面预览

![Astrolime 液态玻璃悬浮面板](docs/images/panel-liquid-glass.jpg)

![Astrolime 液态玻璃近景](docs/images/panel-zoom.jpg)

---

## 核心特性

- **原生液态玻璃与多主题切换**
  - **液态玻璃**：基于 HarmonyOS API 26 `CustomDialog` + `uiMaterial.ImmersiveMaterial`（`ULTRA_THIN` + `colorInvert`），与桌面文件夹同源的原生光学边缘折射与自动反色。
  - **深色毛玻璃**：高半径高斯模糊半透暗色玻璃。
  - **极简暗黑**：高对比纯黑曜石实体质感。
  - **跨进程即时生效**：在设置页切换主题、语音引擎或快捷输入法后，悬浮面板毫秒级同步刷新。
- **双语音识别引擎**
  - **端侧离线（Core Speech Kit）**：系统内置离线中文识别（`zh-CN`），零配置、流式实时上屏，语音不出本机。
  - **云端 API（OpenAI / Whisper 兼容）**：支持自定义 Endpoint URL、Bearer API Key、Model、Language 与 Prompt，轻松接入 OpenAI、Groq 或自建 Faster-Whisper 服务。
- **华为式高效触控微操**
  - **按住说话 · 上滑取消**：长按中央玻璃圆钮实时录音聆听，上滑超过 44 vp 松手立即取消。
  - **华为式智能删除**：轻点删除键退格 1 字；按住左滑按滑动距离动态连续删除（状态栏实时预览已删字数与内容），**不松手右滑即可逐字撤销恢复**。
  - **复制 / 粘贴 / 动态回车**：直接对接系统 `ExtendAction.COPY / PASTE` 与编辑框 `enterKeyType`（自动显示「发送 / 搜索 / 前往 / 完成 / 换行」）。
  - **光标左下方防抖停靠 + 1:1 拖拽**：弹出时避开当前输入行，按住左侧网格手柄或状态栏可 1:1 跟手拖动。
- **一键切换输入法**
  - 在设置页 **「外观与交互 → 一键切换目标输入法」** 中指定常用键盘（默认自动优先**小艺输入法**）。
  - **轻点**悬浮面板右上角键盘图标即可一键直接切换；**长按**仍可呼出系统输入法完整列表。

---

## 安装指南

### 1. 下载未签名 HAP

本项目代码开源并通过 GitHub Actions 自动构建分发，**不内置私人签名证书**。Releases 页面提供的是**未签名 HAP（`Astrolime-*-unsigned.hap`）**，零售鸿蒙设备无法直接 `hdc install`，需先签名再安装。

- **Releases 下载**：https://github.com/Astrokoala-Studio/astrolime/releases/latest
- **CI 滚动构建产物**：在 [Actions](https://github.com/Astrokoala-Studio/astrolime/actions) 任意成功的 `Build Unsigned HAP` 任务中下载 `Astrolime-unsigned-hap`。

下载后可校验 SHA256（与 Release 中的 `SHA256SUMS.txt` 比对）：

```bash
# macOS / Linux
shasum -a 256 Astrolime-1.0.0-unsigned.hap

# Windows PowerShell
Get-FileHash .\Astrolime-1.0.0-unsigned.hap -Algorithm SHA256
```

### 2. 签名并安装（三选一）

> 零售 HarmonyOS 设备仅信任华为签发的调试/发布证书与 Profile（含设备 UDID）。以下方法均源自社区成熟实践（参考 [Clash-Mate-for-HarmonyOS](https://github.com/levinrinco/Clash-Mate-for-HarmonyOS)）。

#### 方法 A：DevEco Studio 自动签名（最推荐）

适合有 Mac / Windows 电脑且已安装 DevEco Studio 的用户：

1. 克隆本仓库并用 **DevEco Studio** 打开项目根目录：
   ```bash
   git clone https://github.com/Astrokoala-Studio/astrolime.git
   ```
2. 打开 `File → Project Structure → Project → Signing Configs`。
3. 勾选 **Automatically generate signature**，按提示登录华为账号。
4. 用 USB 或无线调试（`hdc tconn <PC_IP>:<PORT>`）连接 MateBook Fold，直接点击 **Run** 部署，或构建出已签名 HAP 后安装。

#### 方法 B：鸿蒙安装助手 `hap-installer`（Windows GUI，免配环境）

适合不想安装 DevEco Studio 的 Windows 用户：

1. 前往仓库下载发布版：https://github.com/amw1933/hap-installer
2. 开启鸿蒙电脑「开发者选项 → USB 调试 / 无线调试」并连接 Windows。
3. 打开 `hap-installer`，登录华为账号，将下载好的 `Astrolime-1.0.0-unsigned.hap` 拖入窗口，点击**签名并安装**。

> **安全提示**：第三方图形工具需要登录华为账号并生成临时调试 Profile，建议仅从其官方 GitHub Releases 下载，并在可信环境中使用。

#### 方法 C：小白调试助手 `auto-installer`（跨平台安装工具）

适合多平台或希望使用自己证书/调试材料的用户：

- 仓库地址：https://github.com/likuai2010/auto-installer
- 按仓库说明连接设备并导入 `Astrolime-1.0.0-unsigned.hap` 即可完成自动签名与安装。

#### 方法 D：使用 `hap-sign-tool.jar` 命令行重签（已有 `.cer` / `.p7b` / `.p12`）

```bash
java -jar hap-sign-tool.jar sign-app \
  -mode localSign \
  -keyAlias "<你的KeyAlias>" \
  -signAlg SHA256withECDSA \
  -appCertFile "<app.cer>" \
  -profileFile "<profile.p7b>" \
  -inFile "Astrolime-1.0.0-unsigned.hap" \
  -keystoreFile "<app.p12>" \
  -outFile "Astrolime-1.0.0-signed.hap" \
  -keyPwd "<key密码>" \
  -keystorePwd "<store密码>" \
  -signCode "1"

hdc install Astrolime-1.0.0-signed.hap
```

> **关于签名过期与覆盖安装**：调试证书与 Profile 存在有效期。使用同一 `.p12` 重签后可执行 `hdc install -r` 保留数据覆盖更新；若更换了签名密钥，需先 `hdc uninstall com.astrolime.harmony` 后重新安装。

---

## 首次使用配置

1. 从桌面打开 **Astrolime**，在「概览与权限」页面点击 **「申请麦克风权限」** 并允许。
2. 点击 **「打开系统输入法设置」**（`系统设置 → 系统和更新 → 语言和输入法`）：
   - 启用 **Astrolime**。
   - **重要**：务必为 Astrolime 开启 **「完整体验模式」**，否则系统「基础模式」会拦截麦克风录音与云端网络请求。
3. 将当前输入法切换为 **Astrolime**，并在「外观与交互」中挑选喜欢的主题与一键切回目标（默认优先**小艺输入法**）。
4. 在平板触控模式下（拔掉外接键盘或折叠为平板形态），前往「测试沙盒」或任意输入框点击即可弹出悬浮语音面板。

---

## 本地构建与 CI 发布流程

### 本地构建未签名 HAP

```bash
# 依赖 DevEco Studio (API 26 SDK)
./scripts/build-hap.sh
# 产物位于 dist/Astrolime-<version>-unsigned.hap 与 dist/SHA256SUMS.txt
```

部署到局域网无线调试设备（需已配置 `hapsign`）：

```bash
./scripts/deploy-pc.sh <IP>:<PORT>
```

### GitHub Actions CI & Tag 自动发布

- **持续集成（`.github/workflows/build.yml`）**：每次向 `main` 推送或提交 PR 时，自动在 `ghcr.io/dalongzhuazi/harmonyos-ci:api26r`（HarmonyOS API 26 工具链镜像）中执行 `ohpm install --all` 与 `hvigorw assembleHap -p buildMode=release`，产出并上传未签名 HAP Artifact。
- **版本发布（`.github/workflows/release.yml`）**：推送 `v*` 标签即可自动构建并发起 GitHub Release，附件包含 `Astrolime-<version>-unsigned.hap` 与 `SHA256SUMS.txt`：

```bash
git tag -a v1.0.0 -m "Astrolime v1.0.0"
git push origin v1.0.0
```

---

## 开源协议

本项目采用 [MITNC-1.0 License](LICENSE) 开源。
