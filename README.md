# windows-tools

自制 Windows 小工具集合。每个工具一个独立目录，自带说明文档，尽量做到"拷贝即用、配置极少"。

## 目录树

```
windows-tools/
├── README.md                         本文件（总览与索引）
├── .gitignore                        忽略规则
├── bat-encoding-converter/           BAT 编码转换器（GBK ↔ UTF-8）
│   ├── README.md                     工具说明、编码原则与排障
│   ├── BatEncodingConverter.bat      双击启动器（纯 ASCII 内容）
│   └── BatEncodingConverter.ps1      主程序（UTF-8 with BOM）
└── llamacpp-onekey-start/            llama.cpp 一键启动工具
    ├── README.md                     工具简介与快速开始
    └── OneKeyTool/                   可直接拷贝的工具文件夹
        ├── OneKeyStart.bat           Windows 双击入口
        ├── OneKeyStart.ps1           主逻辑（读配置→生成预设→启动）
        ├── build_presets.py          扫描 GGUF 生成 models.ini
        ├── gguf_info.py              无依赖 GGUF 头部解析器
        ├── config.ini                本机配置（模型目录/端口/性能参数）
        ├── config.example.ini        配置模板
        ├── models.ini                运行时生成物示例（不纳入版本管理也可）
        └── llamacpp启动工具设计及操作使用.md  设计与操作手册
```

## 工具列表

| 工具 | 目录 | 说明 | 适用场景 |
|---|---|---|---|
| BAT 编码转换器 | [`bat-encoding-converter/`](bat-encoding-converter/) | 拖放 bat/cmd，在 GBK/936 与 UTF-8 无 BOM 间双向转换；自动识别编码、备份、检测 `chcp` 冲突 | 中文 bat 乱码 / 系统代码页在 936 与 65001 间切换后批量修复脚本编码 |
| llama.cpp 一键启动工具 | [`llamacpp-onekey-start/`](llamacpp-onekey-start/) | 自动扫描 GGUF 模型、按架构生成最优预设、单进程路由模式启动 llama-server | 本地部署 llama.cpp / OpenAI 兼容 API / 多模型按需切换 |

## 设计原则

- **零第三方依赖**：脚本仅用系统自带 PowerShell 与 Python 标准库。
- **配置外置**：路径、端口、性能参数集中在 `config.ini`，换机器只改配置。
- **可移植**：工具文件夹整体拷贝即可，不写死安装路径。
- **中文友好**：文档与界面中文，代码注释规避 PowerShell 5.1 的 UTF-8 BOM 陷阱（见各工具说明）。

## 使用约定

1. 每个工具目录内都有独立 `README.md` 或详细说明文档，先读它。
2. 带 `config.example.ini` 的工具，复制为 `config.ini` 后按本机情况修改。
3. 运行时生成物（如 `models.ini`、日志、`__pycache__`）建议加入 `.gitignore`，不提交个人路径。
