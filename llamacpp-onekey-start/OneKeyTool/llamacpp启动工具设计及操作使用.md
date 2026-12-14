# llama.cpp 一键启动工具（OneKeyTool）设计及操作使用

## 一、它解决什么问题

官方 llama.cpp 的 Windows 预编译包只是"一堆 exe + dll"，每次下载解压后都要手动拼一长串命令行参数才能启动服务。本工具把启动逻辑固化成一个可移植文件夹：

- 自动扫描模型目录，读取每个 GGUF 头部的**真实架构**（MoE / Dense）
- 按架构套用经过本机实测的最优参数，生成 `models.ini` 预设
- 一条命令启动 **llama-server 路由模式**：单进程管理全部模型，按需加载，通过模型名切换，不用给每个模型写 `.bat`
- 仅依赖系统 Python（无第三方库）

目标效果：**以后从官方下载解压 llama.cpp，把 `OneKeyTool` 文件夹整个拷进去，改一下 `config.ini` 就能用。**

## 二、文件夹结构

```
llama.cpp 根目录/                      ← 官方解压出来的目录（llama-server.exe 在此）
├── llama-server.exe                   ← 官方文件，工具会调用它
├── ...（官方 dll / exe，不要动）
└── OneKeyTool/                        ← 本工具，整目录拷贝即可移植
    ├── OneKeyStart.bat                ← 双击入口（自动选 pwsh 或 PowerShell 5.1）
    ├── OneKeyStart.ps1                ← 主逻辑：读配置 → 生成预设 → 启动服务
    ├── build_presets.py               ← 扫描 GGUF、生成 models.ini
    ├── gguf_info.py                   ← 无依赖 GGUF 头部解析器（被 build_presets 调用）
    ├── config.ini                     ← 【唯一需要改的文件】本机配置
    ├── config.example.ini             ← 配置模板/备份
    ├── models.ini                     ← 运行时自动生成（勿手改）
    └── llamacpp启动工具设计及操作使用.md  ← 本文档
```

工具文件与官方文件的边界：`OneKeyTool` 之外的所有文件（`llama-server.exe`、`ggml*.dll`、`cublas*.dll` 等）都是官方包内容，工具只**读取**根目录里的 `llama-server.exe`，不修改、不依赖其他官方文件。

## 三、工作原理与参数设计

### 1. 启动链路

```
OneKeyStart.bat
  └─ (pwsh 优先，否则 powershell 5.1) OneKeyStart.ps1
       ├─ 读取 config.ini
       ├─ python build_presets.py  →  生成 OneKeyTool/models.ini
       └─ <上级目录>/llama-server.exe --models-preset models.ini
                                      --models-max N --host 127.0.0.1 --port P
```

### 2. 为什么这样设计（关键决策与实测依据）

| 设计 | 原因 |
|---|---|
| **路由模式**（`--models-preset`，一个进程管全部模型） | 11 个模型合计超 100GB，12GB 显存不可能同时驻留；按需加载、切换时自动卸载，无需逐模型脚本 |
| **MoE：`override-tensor = \.ffn_.*_exps\.=CPU`** | 专家权重放 CPU 是**必需**项，去掉实测暴跌到 7.7 tok/s |
| **MoE：gpu-layers 48** | 实测 41~48 最优，旧配置 28 只有 18.8 tok/s；shared expert 不被该正则匹配，留在 GPU 反而更快 |
| **Dense：gpu-layers 99** | 显存够时全卸载，速度最快 |
| **KV 缓存 q4_0 + flash-attn + ctx 65536** | 长上下文（DSH agent 的 1~2 万 token prompt）与显存占用的平衡 |
| **threads 8** | 13700K 只用 8 个 P 核，实测比 16 线程快 |
| **不开投机解码** | draft-mtp / ngram 在本机对 Qwen4 无效且更慢 |
| **分片合并** | `xxx-00001-of-00002.gguf` 合并成一条预设，剩余分片写成 `shard =`，否则路由会把半个模型当独立模型加载 |
| **mmproj 自动配对** | 同目录 `mmproj*.gguf` 自动挂到主模型，支持多模态 |
| **GGUF 头部读取而非文件名猜测** | 架构识别准确，换模型不用改规则 |
| **PowerShell 5.1 兼容（UTF-8 BOM）** | 本机没有 `pwsh`，bat 回退到 PS 5.1；它把无 BOM 的 UTF-8 当 GBK，中文注释会吞掉引号导致解析崩溃。`OneKeyStart.ps1` **必须带 BOM 保存** |

### 3. 参数来源

`config.ini` 是唯一配置入口，`build_presets.py` 读取它生成 INI：

| 键 | 含义 | 默认值 |
|---|---|---|
| `models_dir` | GGUF 模型目录（递归扫描） | `D:\AIStore\ComfyModels\LLM\models` |
| `port` | 服务端口 | `8086` |
| `models_max` | 同时驻留模型数 | `1` |
| `moe_gpu_layers` | MoE GPU 层数 | `48` |
| `dense_gpu_layers` | Dense GPU 层数 | `99` |
| `ctx_size` | 上下文长度 | `65536` |
| `kv_type` | KV 量化类型 | `q4_0` |
| `threads` | 线程数 | `8` |

## 四、操作步骤

### 首次部署（拷到新解压的 llama.cpp 目录）

1. 从官方下载并解压 llama.cpp Windows 包，确认根目录有 `llama-server.exe`。
2. 把整个 `OneKeyTool` 文件夹拷贝进该根目录。
3. 用记事本/VS Code 打开 `OneKeyTool\config.ini`：
   - 改 `models_dir` 为本机 GGUF 所在目录；
   - 改 `port`（若与 DSH llamacpp provider 端口不同）；
   - 显存不是 12GB 时按需改 `moe_gpu_layers` / `dense_gpu_layers`；
   - 其他保持默认。
4. 确认系统能找到 Python：命令行执行 `python --version` 或 `py -3 --version` 有输出即可（无需 pip 安装任何库）。
5. 双击 `OneKeyTool\OneKeyStart.bat`。

### 日常使用

- **启动**：双击 `OneKeyStart.bat`，看到 `listening on http://127.0.0.1:<port>` 即成功。
- **验证**：浏览器打开 `http://127.0.0.1:<port>/models`，应返回模型列表 JSON。
- **切换模型**：调用 OpenAI 兼容接口 `http://127.0.0.1:<port>/v1/chat/completions`，`model` 字段填预设名（即 GGUF 文件名去扩展名，如 `Qwen3-4B-Instruct-2507-Q4_K_M`）。首次请求某模型会触发加载。
- **停止**：在窗口按 `Ctrl+C`。
- **改配置后**：重跑 bat 即自动重新生成 `models.ini` 并生效。

### 接入 DSH

DSH 的 `llamacpp` provider 默认指向 `127.0.0.1:8086`，与默认 `port` 一致；确保 provider 配置的模型名与 `/models` 返回的 `id` 相同即可。

## 五、常见问题

**Q1：启动报 `找不到 llama-server.exe`**
工具默认在 `OneKeyTool` 的**上级目录**找。确认文件夹是放在 llama.cpp 根目录（与 `llama-server.exe` 同级）而非更深层级。

**Q2：PowerShell 报"语句块中缺少右 }"/"意外的标记 )"**
`OneKeyStart.ps1` 被保存成了 UTF-8 无 BOM。用 VS Code 打开 → 另存为 → 编码选 **UTF-8 with BOM**。不要用会去掉 BOM 的编辑器改它。

**Q3：报 `找不到 Python`**
把 Python 安装目录加入 PATH，或确认 `py -3 --version` 可用。

**Q4：`generated ... 0 presets`**
`models_dir` 配错或目录下没有 `.gguf` 文件。检查路径，注意工具会递归扫描子目录。

**Q5：某模型加载失败/显存溢出**
把 `models_max` 设为 1；MoE 模型把 `moe_gpu_layers` 调低（如 32）；Dense 调低 `dense_gpu_layers`。

**Q6：多模态模型不识别图片**
确认模型目录有 `mmproj-*.gguf`，工具会自动配对并在 INI 里写 `mmproj =`。

## 六、维护与边界

- 重新生成预设不会破坏任何官方文件，只会覆盖 `OneKeyTool\models.ini`。
- `models.ini` 是生成物，手改会在下次启动时被覆盖；要永久改参数请改 `config.ini` 或 `build_presets.py`。
- 若官方新版 llama.cpp 改变了 preset INI 的键名规范，只需调整 `build_presets.py` 里写出的键名，其余逻辑不变。
- 本机已验证环境：RTX 3060 12GB / Windows PowerShell 5.1 / Python 3.13；10 个预设（MoE 6、Dense 4），`GET /models` 返回 HTTP 200。
