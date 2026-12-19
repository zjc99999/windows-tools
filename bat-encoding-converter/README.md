# BAT 编码转换器（GBK/936 ↔ UTF-8 无 BOM）

一个带图形界面的小工具，用来解决 Windows 中文 bat/cmd 脚本的编码乱码问题：在 **GBK/936** 和 **UTF-8（无 BOM）** 之间双向转换，支持拖放、自动识别当前编码、转换前备份和冲突警告。

## 快速开始

1. 双击 `BatEncodingConverter.bat` 打开工具。
2. 把要转换的 `.bat` / `.cmd` 文件拖进列表，或点「选择文件...」多选。
3. 列表会自动标注每个文件的当前编码（GBK / UTF-8 无 BOM / UTF-8 带 BOM / ASCII / 未知）。
4. 按需要点：
   - **全部转为 GBK / 936** —— 系统代码页为 936（简体中文 Windows 传统设置）时用这个。
   - **全部转为 UTF-8 (无 BOM)** —— 系统开启「Beta: 使用 Unicode UTF-8 提供全球语言支持」、代码页为 65001 时用这个。
5. 默认每个文件转换前都会备份为 `.bak`（重名时加时间戳），失败可在日志里看到原因。

也可以把多个 `.bat` / `.cmd` 直接拖到 `BatEncodingConverter.bat` 上启动，文件会自动载入列表。

## 文件说明

| 文件 | 作用 |
|---|---|
| `BatEncodingConverter.bat` | 双击启动器。内容为纯 ASCII，避免代码页切换导致路径乱码。 |
| `BatEncodingConverter.ps1` | 主程序（WinForms GUI）。**必须保持 UTF-8 with BOM**，兼容 Windows PowerShell 5.1 的中文显示。 |

无第三方依赖，只需要 Windows 自带的 PowerShell 5.1 或更高版本。

## 核心原则：三者必须一致

```
文件字节编码  ==  脚本内 chcp 代码页  ==  系统当前代码页
```

任何一项不一致，中文 `echo` 就会乱码。常见问题：

- 系统是 936，但文件是 UTF-8 → 双击乱码（用「转为 GBK」解决）。
- 系统是 65001，但文件是 GBK → 双击乱码（用「转为 UTF-8」解决）。
- 文件已转 GBK，但脚本自己有 `chcp 65001` → 运行时又切回 UTF-8，反而更乱。工具会在转换前检测这种冲突并在日志里警告；手动处理时把 `chcp 65001` 改成 `chcp 936` 或删掉该行。

## 识别规则

- 开头字节 `EF BB BF` → UTF-8 带 BOM。
- 严格 UTF-8 解码成功且含非 ASCII 字节 → UTF-8 无 BOM。
- 否则严格 GBK 解码成功 → GBK / ANSI (936)。
- 全 ASCII 字节 → 视为两种编码通用，不重复写入。
- 两者都失败 → 未知/二进制，跳过不处理。

## 为什么 .ps1 必须用 UTF-8 BOM

Windows PowerShell 5.1 读取无 BOM 的 `.ps1` 时按系统 ANSI 代码页解码；本机代码页在 936 / 65001 之间切换时，中文界面文字会乱码。带 BOM 的 UTF-8 能让它稳定识别为 UTF-8。

同理，启动器 `.bat` 保持纯 ASCII 内容，且引用的 `.ps1` 用 ASCII 文件名，避免 cmd 在 936 下把 UTF-8 字节误读成 GBK 路径。

## 已知限制

- 只转换 `.bat` / `.cmd`，其他文本脚本（`.reg`、`.vbs`、`.ps1`）请另存后手动处理。
- 不做内容语义改写：除编码转换外，只会在日志里提示 `chcp` 冲突，不会自动修改脚本内容。
- 转换为 UTF-8 时固定为**无 BOM**；带 BOM 的源文件会去掉 BOM。

## 排障

| 现象 | 处理 |
|---|---|
| 双击 `.bat` 没反应 | 确认 `.bat` 与 `.ps1` 在同一目录；检查日志窗口是否被隐藏；确认系统允许 PowerShell 运行（启动器已带 `-ExecutionPolicy Bypass`）。 |
| 报 `'owershell.exe' is not recognized` | 启动器被非 ASCII 内容写坏了。重新拷贝本目录的 ASCII 版启动器。 |
| 转换后仍乱码 | 搜索脚本内的 `chcp` 行，确认它与目标编码一致；确认系统当前代码页与之一致。 |
| 想恢复原文件 | 用同目录 `.bak` 覆盖；若 `.bak` 已存在则找带时间戳的副本。 |
