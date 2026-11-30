![Azahar Emulator](https://azahar-emu.org/resources/images/logo/azahar-name-and-logo.svg)

# Azahar Artic + ReShade Fork

本 fork 在同一个分支维护两项功能。<br>
This fork maintains two features on a single branch.

- **内置 ReShade / Bundled ReShade**<br>
  Windows x64 构建自带 ReShade 运行库、shader、预设及外壳贴图。新配置使用 Vulkan 时默认启用。可在 **模拟 → 设置 → 图形 → 高级 → API 设置**切换，重开游戏后生效。<br>
  Windows x64 builds include the ReShade runtime, shaders, presets, and shell textures. ReShade is on by default with Vulkan in a fresh configuration. Toggle it under **Emulation → Configure → Graphics → Advanced → API Settings**, then restart the game.
- **Artic Base 读取缓存 / Artic Base read cache**<br>
  客户端在游戏运行中缓存已读数据，并根据连续读取行为预读。3DS 继续运行原有 Artic Base。收益随游戏和连接状况变化。<br>
  The client retains data it has already read and prefetches when it detects sequential reads. The stock Artic Base server runs on the 3DS. Benefits vary with the game and connection.

## Artic 读取流程 / Artic read paths

### 原版 · 按需读取 / Stock · On-demand reads

```mermaid
flowchart LR
    A(["游戏读文件<br/>Game read"]) --> B{"基础缓存命中？<br/>Base cache hit?"}
    B -->|未命中 · Miss| C["向 3DS 读取<br/>Fetch from 3DS"]
    C --> D["保留可缓存数据<br/>Cache eligible data"]
    D --> E(["返回游戏<br/>Return data"])
    B -->|命中 · Hit| E

    classDef terminal fill:#18344d,stroke:#5799cc,color:#ffffff,stroke-width:1px
    classDef decision fill:#303149,stroke:#a09dd4,color:#ffffff,stroke-width:1px
    classDef request fill:#413221,stroke:#d7a85d,color:#ffffff,stroke-width:1px
    class A,E terminal
    class B decision
    class C,D request
```

### 优化版 · 自适应预读 / Fork · Adaptive read-ahead

```mermaid
flowchart TD
    A(["游戏读文件<br/>Game read"]) --> B{"数据已备好？<br/>Ready in cache?"}
    B -->|命中 · Hit| E(["返回游戏<br/>Return data"])
    B -->|未命中 · Miss| C{"同段正在预读？<br/>Matching read in flight?"}
    C -->|是 · Yes| J["限时复用<br/>Bounded join"]
    C -->|否 · No| D["按需读取缺失数据<br/>Fetch missing bytes"]
    J -->|到达 · Ready| E
    J -->|超时 · Timeout| D
    D --> E
    E -.-> F["连续偏移与窗口反馈<br/>Sequential offsets and feedback"]
    F -.-> G["后台预读下一段<br/>Prefetch upcoming bytes"]
    G -.->|供后续读取 · Later reads| B

    classDef terminal fill:#18344d,stroke:#5799cc,color:#ffffff,stroke-width:1px
    classDef decision fill:#303149,stroke:#a09dd4,color:#ffffff,stroke-width:1px
    classDef request fill:#413221,stroke:#d7a85d,color:#ffffff,stroke-width:1px
    classDef background fill:#17463e,stroke:#4ec9ad,color:#ffffff,stroke-width:1px
    class A,E terminal
    class B,C decision
    class J,D request
    class F,G background
```

优化版按偏移识别连续读取，并保留已用数据供回访。虚线表示后台预读如何为后续请求准备数据。<br>
The fork detects sequential offsets and retains consumed data for revisits. Dashed arrows show how background read-ahead supplies later requests.

### 累计读等待对比 / Cumulative read wait

| 场景 / Scenario | 对照 / Baseline | 优化版 / Fork | 少等 / Saved |
| :--- | ---: | ---: | ---: |
| **PQ2 · 整局 2,729 笔**<br/>Full session | 193.42 s（估算 / est.） | **167.21 s** | **26.21 s · 14%** |
| **PQ2 · 片头同一续播区间**<br/>Matched intro segment | 84.39 s（直放 / direct） | **10.22 s**（暂停后 / after pause） | **74.17 s · 88%** |
| **大逆转裁判 2 · 庭审 38 次推进**<br/>The Great Ace Attorney 2 · 38 advances | 19.47–20.06 s（原版 / stock） | **3.98 s** | **15.49–16.08 s · ≈80%** |

PQ2 片头对比的是**同一个优化版**直放和暂停约 30 秒后续播的同一段，暂停读入的 **6.46 MiB** 全部用上。大逆 2 本轮有 **190 次**及时命中。<br>
The intro compares direct playback and playback after a roughly 30-second pause on the **same fork build**. All **6.46 MiB** prefetched during the pause were used. The Ace Attorney run recorded **190** ready hits.

### PQ2 整局命中明细 / PQ2 full-session hit breakdown

| 读取类型 / Read type | 匹配笔数 / Reads | 开启实测 / On, measured | 关闭估算 / Off, est. | 少等 / Saved |
| :--- | ---: | ---: | ---: | ---: |
| 提前命中 / Ready prefetch | 19 | ≈0 s | 1.65 s | 1.65 s |
| 在途复用 / In-flight reuse | 146 | 9.61 s | 12.06 s | 2.45 s |
| 回访命中 / Revisit hit | 218 | ≈0 s | 17.28 s | **17.28 s** |
| 启动预热 / Startup warm hit | 94 | ≈0 s | 4.84 s | 4.84 s |
| **合计 / Total** | **477** | **9.61 s** | **35.82 s** | **26.21 s · 73%** |

整局关闭估算只替换这 **477 笔**能匹配历史原版的读取，其余沿用实测值。累计读等待是读取调用耗时之和。<br>
The full-session estimate substitutes stock timings for these **477** matched reads and keeps the measured timings for all others. Read wait is summed across I/O calls.

桌面版在 **模拟 → 设置 → 图形 → 高级 → API 设置**提供默认开启的 **记录 Artic 读取详情**。更改后从下次启动 Artic 游戏起生效，CSV 在日志目录。<br>
The desktop checkbox **Record detailed Artic reads** is on by default under **Emulation → Configure → Graphics → Advanced → API Settings**. Changes apply on the next Artic launch. CSVs appear in the log directory.

## Windows 云构建 / Windows cloud builds

在 **Actions → citra-build → Run workflow** 手动触发只构建 Windows，完成后从 **Artifacts** 下载。<br>
A manual run of **Actions → citra-build → Run workflow** builds Windows packages only. Download them from the run's **Artifacts**.

## 全屏布局 / Fullscreen layouts

以下截图均来自《女神异闻录 Q2》的 Theater 选片界面。<br>
All screenshots show the Theater selection screen in Persona Q2.

默认双屏和单屏保留原生画面范围，应用 LCD 扫描线和轻度锐化。反射边框用于带壳布局。<br>
Default dual screen and single screen retain the native game area with LCD scanlines and mild sharpening. Reflective borders are used by the shell layouts.

1. **Alt+1 · 默认双屏 / Default dual screen**

   ![默认双屏 / Default dual screen](dist/windows/reshade/screenshots/pq2-theater-alt1.jpg)

2. **Alt+2 · 上下双屏，2DS 外壳 / Stacked dual screen, 2DS shell**

   ![上下双屏，2DS 外壳 / Stacked dual screen, 2DS shell](dist/windows/reshade/screenshots/pq2-theater-alt2.jpg)

3. **Alt+3 · 单屏 / Single screen**

   ![单屏 / Single screen](dist/windows/reshade/screenshots/pq2-theater-alt3.jpg)

4. **Alt+4 · 大屏，3DS 外壳 / Large screen, 3DS shell**

   ![大屏，3DS 外壳 / Large screen, 3DS shell](dist/windows/reshade/screenshots/pq2-theater-alt4.jpg)

5. **Alt+5 · 并排双屏，黑色 3DS 外壳 / Side by side, black 3DS shell**

   ![并排双屏，黑色 3DS 外壳 / Side by side, black 3DS shell](dist/windows/reshade/screenshots/pq2-theater-alt5-fullscreen.jpg)

Windows 构建包含基于 [ReShade 6.8.0](https://github.com/crosire/reshade/tree/18deaa52de0c425a78b329e9cb3c497281cd00ec) 的预编译运行库。<br>
The Windows build includes a prebuilt runtime based on [ReShade 6.8.0](https://github.com/crosire/reshade/tree/18deaa52de0c425a78b329e9cb3c497281cd00ec). [源码补丁 / Source patch](dist/windows/reshade/ReShade-6.8.0.patch) · [许可证 / License](dist/windows/reshade/ReShade-LICENSE.md)

## Azahar 上游说明 / Upstream Azahar documentation

![Current Release](https://img.shields.io/github/v/release/azahar-emu/azahar?label=Current%20Release)
![Current Prerelease](https://img.shields.io/github/v/release/azahar-emu/azahar?include_prereleases&label=Current%20Prerelease)

![GitHub Downloads](https://img.shields.io/github/downloads/azahar-emu/azahar/total?logo=github&label=GitHub%20Downloads)
![Google Play Downloads](https://playbadges.pavi2410.com/badge/downloads?id=io.github.lime3ds.android&pretty&label=Play%20Store%20Downloads)
![Flathub Downloads](https://img.shields.io/flathub/downloads/org.azahar_emu.Azahar?logo=flathub&label=Flathub%20Downloads)
![CI Build Status](https://github.com/azahar-emu/azahar/actions/workflows/build.yml/badge.svg)

**Azahar** is a free and open-source high level Nintendo 3DS emulator for PC and mobile devices. Our goal is to give 3DS owners a place to enjoy their library of titles with improvements to the original hardware, such as higher resolutions, modern controllers or save states. The emulator also serves as a debugging hub for homebrew developers and as a research and preservation platform for the 3DS ecosystem.

The project continues the legacy of **Citra** and is actively developed by a community of contributors.

*Azahar is not affiliated with or endorsed by Nintendo.*

# Installation

### Windows

Azahar is available as both an installer and a zip archive.

Download the latest release in your preferred format from the [Releases](https://github.com/azahar-emu/azahar/releases) page.

If you are unsure of whether you want to use MSVC or MXE, use MXE.

---

### MacOS

To download a build that will work on all Macs, you can download the `macos-universal` build on the [Releases](https://github.com/azahar-emu/azahar/releases) page.

Alternatively, if you wish to download a build specifically for your Mac, you can choose either:

- `macos-arm64` for Apple Silicon Macs
- `macos-x86_64` for Intel Macs

---

### Android

There are two variants of Azahar available on Android, those being the Vanilla and Google Play builds.

The Vanilla build is technically superior, as it uses an alternative method of file management which is faster, but isn't permitted on the Google Play store.

For most users, we currently recommended downloading Azahar on Android via the Google Play Store for ease of accessibility:

<a href='https://play.google.com/store/apps/details?id=io.github.lime3ds.android'><img width='180' alt='Get it on Google Play' src='https://raw.githubusercontent.com/pioug/google-play-badges/06ccd9252af1501613da2ca28eaffe31307a4e6d/svg/English.svg'/></a>

Alternatively, you can install the app using Obtainium, allowing you to use the Vanilla variant:
1. Download and install Obtainium from [here](https://github.com/ImranR98/Obtainium/releases) (use the file named `app-release.apk`)
2. Open Obtainium and click 'Add App'
3. Type `https://github.com/azahar-emu/azahar` into the 'App Source URL' section
4. Click 'Add'
5. Click 'Install', and select the preferred variant

If you wish, you can also simply install the latest APK from the [Releases](https://github.com/azahar-emu/azahar/releases) page.

Keep in mind that you will not recieve automatic updates when installing via the APK.

---

### Linux

The recommended format for using Azahar on Linux is the Flatpak available on Flathub:

<a href='https://flathub.org/apps/org.azahar_emu.Azahar'><img width='180' alt='Download on Flathub' src='https://dl.flathub.org/assets/badges/flathub-badge-en.png'/></a>

Azahar is also available as an AppImage on the [Releases](https://github.com/azahar-emu/azahar/releases) page.

There are two variants of the AppImage available, those being `azahar.AppImage` and `azahar-wayland.AppImage`.

If you are unsure of which variant to use, we recommend using the default `azahar.AppImage`. This is because of upstream issues in the Wayland ecosystem which may cause problems when running the emulator (e.g. [#1162](https://github.com/azahar-emu/azahar/issues/1162)).

Unless you explicitly require native Wayland support (e.g. you are running a system with no Xwayland), the non-Wayland variant is recommended.

The Flatpak build of Azahar also has native Wayland support disabled by default. If you require native Wayland support, it can be enabled using [Flatseal](https://flathub.org/en/apps/com.github.tchx84.Flatseal).

# Build instructions

Please refer this repository's [wiki](https://github.com/azahar-emu/azahar/wiki/Building-From-Source) for build instructions

# How can I contribute?

### Pull requests

If you want to implement a change and have the technical capability to do so, we would be happy to accept your contributions.

If you are contributing a new feature, it is highly suggested that you first make a Feature Request issue to discuss the addition before writing any code. This is to ensure that your time isn't wasted working on a feature which isn't deemed appropriate for the project.

After creating a pull request, please don't repeatedly merge `master` into your branch. A maintainer will update the branch for you if/ when it is appropriate to do so.

### Language translations

Additionally, we are accepting language translations on [Transifex](https://app.transifex.com/azahar/azahar). If you know a non-english language listed on our Transifex page, please feel free to contribute.

> [!NOTE]
> We are not currently accepting new languages for translation. Please do not request for new languages or language variants to be added.

### Compatibility reports

Even if you don't wish to contribute code or translations, you can help the project by reporting game compatibility data to our compatibility list.

To do so, simply read https://github.com/azahar-emu/compatibility-list/blob/master/CONTRIBUTING.md and follow the instructions.

Contributing compatibility data helps more accurately reflect the current capabilities of the emulator, so it would be highly appreciated if you could go through the reporting process after completing a game.

# Minimum requirements

Below are the minimum requirements to run Azahar:

### Desktop

```
Operating System: Windows 10 (64-bit), MacOS 13.4 (Ventura), or modern 64-bit Linux
CPU: x86-64/ARM64 CPU (Windows for ARM not supported).
     Single core performance higher than 1,800 on Passmark.
     SSE4.2 required on x86_64.
GPU: OpenGL 4.3 or Vulkan 1.1 support
Memory: 2GB of RAM. 4GB is recommended
```
### Android

```
Operating System: Android 10.0+ (64-bit)
CPU: Snapdragon 835 SoC or better
GPU: OpenGL ES 3.2 or Vulkan 1.1 support
Memory: 2GB of RAM. 4GB is recommended
```

# What's next?

We share public roadmaps for upcoming releases in the form of GitHub milestones.

You can find these at https://github.com/azahar-emu/azahar/milestones.

# Join the conversation

We have a community Discord server where you can chat about the project, keep up to date with the latest announcements, or coordinate emulator development.

Join at https://discord.gg/4ZjMpAp3M6
