# ChatGPT Switcher for Windows

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
![Platform: Windows](https://img.shields.io/badge/platform-Windows%2010%2F11-blue)
![PowerShell 5.1+](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE)
[![Based on kociden/chatgpt-switcher](https://img.shields.io/badge/original-kociden%2Fchatgpt--switcher-green)](https://github.com/kociden/chatgpt-switcher)

Switch seamlessly between multiple **ChatGPT desktop app** accounts on Windows — styled like Google's familiar account chooser. Select an account from a compact, distraction-free picker window to launch it in its own isolated ChatGPT instance. You can even run several accounts side by side simultaneously!

A lightweight, dependency-free PowerShell tool with built-in **English & Japanese** localization (`-Lang en|ja`, auto-detected from your Windows UI language). **No complex installer, no persistent background bloat, and 100% auditable open-source code.** Your existing desktop sign-in remains untouched as **"Main"**.

> 🌐 **Language Switcher**:
> - [日本語 README はこちら / Japanese README](docs/README.ja.md)

---

## 💡 Why This Exists

While the ChatGPT **web** app allows basic switching between up to two accounts, the official Windows **desktop application** (the Microsoft Store package `OpenAI.Codex`) provides no account switching at all. Users are forced to manually log out, solve verification prompts, and log back in every time they need to jump between work, personal, and project accounts.

**ChatGPT Switcher** solves this limitation by providing true multi-profile management for the desktop app:
- One click to launch any account.
- Independent logins, cookies, and local caches.
- Option to share project workspaces or keep them strictly isolated.
- Native Windows 10/11 taskbar, system tray, and jump list integration.

---

## ✨ Features

- **Account Picker Window** — A clean, minimal GUI (similar to Google’s account switcher) showing your accounts with color-coded avatar initials and active status badges.
- **Complete Session Isolation** — Each account maintains its own Electron `user-data` directory and `CODEX_HOME`. Logins and session tokens never collide or overwrite each other.
- **Simultaneous Instances** — Open your Work and Personal accounts side by side in distinct windows at the same time.
- **Per-Account Desktop Shortcuts** — Automatically generates desktop shortcuts for registered accounts (e.g., `ChatGPT - Work.lnk`) so you can launch straight into a specific profile.
- **Taskbar Jump List Integration** — Pin the switcher to your Windows taskbar. Right-clicking the pinned icon displays your accounts directly in the Windows Jump List for instant access.
- **System Tray Mode** — Run minimized in the notification area. Left-click to open the picker, or right-click to launch any account or configure settings.
- **Bilingual UI (EN / JA)** — Automatically uses English or Japanese based on your Windows display language, or override with `-Lang en` / `-Lang ja`.
- **Preserves Your Default Login** — Your existing ChatGPT desktop configuration is automatically recognized and preserved as **"Main"**. Nothing is overwritten or erased.
- **Zero External Dependencies** — Written purely in native Windows PowerShell 5.1 / 7+ and Windows Forms. No Node.js, Python, or third-party background services required.

---

## 🔄 Two Account Modes

When creating an account, you can choose between two operational modes depending on your workflow:

| Mode | Simultaneous Windows? | Project & Chat Data | Best For |
|---|---|---|---|
| **Isolated (Default)** | ✅ **Yes** (multiple accounts side-by-side) | Completely separate `CODEX_HOME` and Electron caches. | Keeping work and personal contexts strictly segregated with independent project histories. |
| **Full-Share (`-Shared`)** | ⚠️ **One at a time** | Uses the official `~/.codex` directory, sharing projects, chats, and global configs. Only `auth.json` is swapped on launch. | Working with the same local Codex projects and chats across different logins. |

> [!NOTE]
> **Full-Share Mode Safety**: `auth.json` is automatically backed up to `~/.codex/auth.json.switcher-bak` before every switch. If a swap ever encounters an unexpected error, your data remains safe and login can be restored.

---

## 🛠️ How It Works Under the Hood

The official ChatGPT Windows desktop application is an Electron application that honors standard environment variables and launch arguments:

```mermaid
flowchart TD
    Launcher["ChatGPT-Switcher.cmd / src/ChatGPT-Switcher.ps1"] --> Config["%USERPROFILE%\\ChatGPT-Accounts\\accounts.json"]
    Config --> ModeCheck{"Mode?"}

    ModeCheck -- "Isolated" --> IsoDir["%USERPROFILE%\\ChatGPT-Accounts\\&lt;id&gt;\\"]
    IsoDir --> IsoEnv["Set CODEX_HOME & CODEX_ELECTRON_USER_DATA_PATH<br/>Launch ChatGPT.exe --user-data-dir"]
    IsoEnv --> Window1["Isolated ChatGPT Window (Simultaneous)"]

    ModeCheck -- "Full-Share" --> SharedDir["Real ~/.codex"]
    SharedDir --> AuthSwap["Swap auth.json from stored profile"]
    AuthSwap --> Window2["Shared ChatGPT Window (One at a time)"]
```

| Parameter | Configuration Path | What It Isolates |
|---|---|---|
| **Electron User Data** | `CODEX_ELECTRON_USER_DATA_PATH` + `--user-data-dir=` | Cookies (ChatGPT web login session), local settings, GPU caches. |
| **Codex Home** | `CODEX_HOME` | Authentication credentials (`auth.json`), local sessions, project configuration. |

Each profile is stored under `%USERPROFILE%\ChatGPT-Accounts\<id>\` containing isolated `electron\` and `codex\` folders.

---

## 📋 System Requirements

- **Operating System**: Windows 10 (1809+) or Windows 11.
- **ChatGPT App**: The official desktop app installed via [Microsoft Store](https://apps.microsoft.com/) (`OpenAI.Codex`) or winget:
  ```powershell
  winget install --id 9PLM9XGG6VKS -s msstore
  ```
- **PowerShell**: Windows PowerShell 5.1 (pre-installed on Windows) or PowerShell 7+.

---

## 🚀 Installation

### Option A — One-Liner (Recommended)

Open PowerShell and execute:

```powershell
irm https://raw.githubusercontent.com/groov33/chatgpt-switcher/main/scripts/install.ps1 | iex
```

This installs the switcher into `Documents\ChatGPT-Switcher` and creates convenient Start Menu and Desktop shortcuts. It does not modify system files or require administrative privileges.

### Option B — Manual Setup

1. Clone or download this repository:
   ```bash
   git clone https://github.com/groov33/chatgpt-switcher.git
   ```
2. Move the `chatgpt-switcher` directory to a folder of your choice (e.g., `Documents\ChatGPT-Switcher`).
3. Double-click **`ChatGPT-Switcher.cmd`** to start.

> [!TIP]
> The `.cmd` launcher automatically applies `-ExecutionPolicy Bypass` for the running process only, so you do not need to change your machine-wide PowerShell execution policy.

---

## 🖥️ Usage

### Quick Start Guide

1. Double-click **`ChatGPT-Switcher.cmd`** to open the picker window.
2. Click **`＋ Add account`**, enter a profile name (e.g., `Work`, `Personal`, or `Client`).
3. Choose whether you want **Isolated mode** (recommended) or **Full-share mode**.
4. A fresh ChatGPT window will open displaying the login screen. Sign in to your account.
5. From then on, simply launch the switcher and select the account. An individual desktop shortcut (`ChatGPT - <Name>.lnk`) is also created automatically!

### Managing Accounts in the Picker

Right-click any registered account button in the picker window for quick actions:
- **Save current login to this account** *(Full-share accounts only)*
- **Create desktop shortcut**
- **Rename**
- **Delete this account...** *(Removes local profile data without affecting your server-side ChatGPT account)*

---

## ⌨️ Command-Line Interface (CLI)

You can script or automate the switcher using CLI flags with either `ChatGPT-Switcher.cmd` or `powershell -File src\ChatGPT-Switcher.ps1`:

| Command Flag | Description |
|---|---|
| *(no arguments)* | Opens the graphical account picker window. |
| `-Launch <name>` | Launches the specified account (brings window to front if already running). |
| `-Add <name>` | Adds a new account profile and creates a desktop shortcut. |
| `-Add <name> -Shared` | Adds a new account profile in Full-share mode. |
| `-SaveAuth <id>` | Saves current `~/.codex/auth.json` login state into the specified shared account. |
| `-Remove <name>` | Removes an account and cleans up its local cache folder. |
| `-List` | Lists all registered accounts and indicates which are currently running. |
| `-Setup` | Creates launcher shortcuts on your Desktop and Start Menu, and registers Jump Lists. |
| `-Tray` | Starts the background system tray icon. |
| `-AutoStartTray` | Registers the system tray icon to launch automatically on Windows login. |
| `-Diagnose` | Runs a complete environment diagnostic (app paths, MSIX packages, active processes). |
| `-Lang <en\|ja>` | Forces English or Japanese UI/CLI messages (defaults to `auto`). |
| `-Version` | Displays the current script version. |
| `-Help` | Displays CLI usage help. |

---

## 📁 Project Structure

```text
chatgpt-switcher/
├── ChatGPT-Switcher.cmd     # Windows entry point (double-click & CLI wrapper)
├── LICENSE                  # MIT License
├── README.md                # Project documentation (English)
├── docs/                    # Additional docs (README.ja.md, CHANGELOG.md, CONTRIBUTING.md)
├── locales/                 # UI & CLI localization strings (en.json, ja.json)
├── scripts/                 # Web installer (install.ps1)
├── src/                     # Modular PowerShell source files
│   ├── ChatGPT-Switcher.ps1 # CLI/GUI entry point and module loader
│   ├── Common.ps1           # Localization, logging, dialogs, utilities
│   ├── AppDetection.ps1     # Store (OpenAI.Codex) & installer detection
│   ├── Config.ps1           # Account CRUD and accounts.json persistence
│   ├── Launcher.ps1         # Process tracking, isolated & Full-Share launch
│   ├── NativeShell.ps1      # Windows AppUserModelID, Jump List, shortcuts
│   ├── PickerGui.ps1        # WinForms account picker window
│   ├── TrayGui.ps1          # System tray icon and menu
│   └── Diagnostics.ps1      # -Diagnose report & -Help output
└── tests/                   # Pester unit and structure tests
```

---

## 📌 Taskbar & Jump List Integration

To pin ChatGPT Switcher to your Windows Taskbar with Jump List support:
1. Run `ChatGPT-Switcher.cmd -Setup` (or click **Settings ▾** → **Create shortcuts** in the picker).
2. Open your Start Menu and find **ChatGPT Switcher**.
3. Right-click it and choose **Pin to taskbar**.
4. Now, right-clicking the pinned icon on your taskbar will open a **Jump List** displaying all your accounts, allowing you to launch any profile directly from the Windows taskbar!

---

## 🔍 Diagnostics & Troubleshooting

If you ever experience issues launching the application or after a major ChatGPT desktop update:
1. Run diagnostics in PowerShell:
   ```cmd
   ChatGPT-Switcher.cmd -Diagnose
   ```
2. The diagnostic output will verify:
   - Microsoft Store package identity (`OpenAI.Codex`)
   - Executable path resolution (`ChatGPT.exe`)
   - Standard and isolated `CODEX_HOME` and Electron data paths
   - Currently active processes and PID associations
   - Log location (`%USERPROFILE%\ChatGPT-Accounts\switcher.log`)

---

## 🗑️ Uninstallation

Because ChatGPT Switcher is completely standalone and does not register system services or registry keys, uninstalling is effortless:
1. Delete your installation folder (e.g., `Documents\ChatGPT-Switcher`).
2. Delete any created shortcuts on your Desktop or Start Menu.
3. *(Optional)* Delete `%USERPROFILE%\ChatGPT-Accounts` to remove local profile caches and session data.

---

## 🤝 Contributing

Contributions, bug reports, and enhancements are welcome! Please check [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md) and [docs/CHANGELOG.md](docs/CHANGELOG.md) for guidelines and release history.

---

## 🙏 Credits & Acknowledgements

This project is an English localization and enhancement based on the original work by **[kociden](https://github.com/kociden)** ([Alyawmu](https://github.com/kociden/chatgpt-switcher)).

- **Original Project**: [`kociden/chatgpt-switcher`](https://github.com/kociden/chatgpt-switcher)
- **Original Author**: [kociden](https://github.com/kociden)
- **English Localization & Repository**: [groov33](https://github.com/groov33)
- **Conceptual Inspirations**:
  - [ccheney/chatgpt-multi-account](https://github.com/ccheney/chatgpt-multi-account) (macOS)
  - [Ducksss/codex-profiles](https://github.com/Ducksss/codex-profiles) (macOS)

Special thanks to the original author for discovering the Electron and Codex environment flags and developing the foundational Windows architecture.

---

## 📄 License

This project is open-source software licensed under the [MIT License](LICENSE).
Original Copyright (c) 2026 Alyawmu / kociden.
English Edition maintained by groov33.
