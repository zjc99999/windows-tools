# llama.cpp 一键启动工具（OneKeyTool）

自动扫描 GGUF 模型、按真实架构生成最优预设，并用 **llama-server 路由模式**单进程启动全部模型：按需加载、按模型名切换，无需给每个模型写脚本。

## 快速开始

1. 从官方下载并解压 llama.cpp Windows 包，确认根目录有 `llama-server.exe`。
2. 把本目录下的 `OneKeyTool/` **整个文件夹**拷进该根目录。
3. 编辑 `OneKeyTool/config.ini`，把 `models_dir` 改成你的 GGUF 模型目录，端口按需要改（默认 `8086`）。
4. 确认系统有 Python（`python --version` 或 `py -3 --version` 可用，无需 pip 安装任何库）。
5. 双击 `OneKeyTool/OneKeyStart.bat`，看到 `listening on http://127.0.0.1:8086` 即成功。
6. 浏览器打开 `http://127.0.0.1:8086/models` 验证返回模型列表。

## 文件说明

- `OneKeyTool/OneKeyStart.bat` —— 双击入口，自动选择 `pwsh` 或 PowerShell 5.1。
- `OneKeyTool/OneKeyStart.ps1` —— 主逻辑：读配置 → 生成预设 → 启动服务。**必须保持 UTF-8 with BOM**。
- `OneKeyTool/build_presets.py` —— 扫描模型目录，读取 GGUF 头部，生成 `models.ini`。
- `OneKeyTool/gguf_info.py` —— 无依赖 GGUF 头部解析器（架构/MoE 判定/大小）。
- `OneKeyTool/config.ini` —— 唯一需要改的配置文件。
- `OneKeyTool/config.example.ini` —— 配置模板备份。
- `OneKeyTool/llamacpp启动工具设计及操作使用.md` —— 完整设计依据、参数出处、操作步骤、常见问题。

## 参数与设计要点

- MoE 模型：专家权重放 CPU（`override-tensor = \.ffn_.*_exps\.=CPU`）+ 48 层 GPU（实测最优）。
- Dense 模型：99 层全 GPU 卸载。
- 公共：ctx 65536、KV q4_0、flash-attn、8 线程、parallel 1、不开投机解码。
- 分片模型自动合并；同目录 `mmproj*.gguf` 自动配对支持多模态。
- 全部参数可在 `config.ini` 覆盖。

详细的实测依据与排障见 [`llamacpp启动工具设计及操作使用.md`](OneKeyTool/llamacpp启动工具设计及操作使用.md)。
