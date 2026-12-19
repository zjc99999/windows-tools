# BAT 编码转换器 (GBK/936 <-> UTF-8 无 BOM)
# 支持：按钮选择文件、把 bat/cmd 拖进列表、启动时传入文件路径
# 运行：Bat编码转换器.bat（建议通过它启动，可绕过执行策略）

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$script:backup = $true
$script:files = New-Object 'System.Collections.Generic.List[string]'

function Get-FileEncodingInfo {
    param([string]$Path)

    try {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
    } catch {
        return @{ Kind = 'ERROR'; Text = $_.Exception.Message; Bytes = $null }
    }

    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        return @{ Kind = 'UTF8BOM'; Text = 'UTF-8 (带 BOM)'; Bytes = $bytes }
    }

    $utf8Strict = [System.Text.UTF8Encoding]::new($false, $true)
    try {
        $null = $utf8Strict.GetString($bytes)
        $hasNonAscii = $false
        foreach ($b in $bytes) { if ($b -gt 0x7F) { $hasNonAscii = $true; break } }
        if (-not $hasNonAscii) {
            return @{ Kind = 'ASCII'; Text = 'ASCII (两种编码通用)'; Bytes = $bytes }
        }
        return @{ Kind = 'UTF8'; Text = 'UTF-8 (无 BOM)'; Bytes = $bytes }
    } catch {
        # 不是合法 UTF-8，继续按 GBK 判断
    }

    $gbkStrict = [System.Text.Encoding]::GetEncoding(
        936,
        [System.Text.EncoderFallback]::ExceptionFallback,
        [System.Text.DecoderFallback]::ExceptionFallback
    )
    try {
        $null = $gbkStrict.GetString($bytes)
        return @{ Kind = 'GBK'; Text = 'GBK / ANSI (936)'; Bytes = $bytes }
    } catch {
        return @{ Kind = 'UNKNOWN'; Text = '未知 / 二进制'; Bytes = $bytes }
    }
}

function Test-ChcpConflict {
    param([string]$Path, [string]$Target, $Info)
    if ($null -eq $Info.Bytes) { return }
    $t = ''
    switch ($Info.Kind) {
        'GBK'     { $t = [System.Text.Encoding]::GetEncoding(936).GetString($Info.Bytes) }
        'UTF8'    { $t = [System.Text.Encoding]::UTF8.GetString($Info.Bytes) }
        'UTF8BOM' {
            $t = [System.Text.Encoding]::UTF8.GetString($Info.Bytes)
            if ($t.Length -gt 0 -and $t[0] -eq [char]0xFEFF) { $t = $t.Substring(1) }
        }
        default   { return }
    }
    if ($Target -eq 'GBK' -and [regex]::IsMatch($t, '(?im)^\s*chcp\s+65001\b')) {
        Write-Log "警告：$Path 内含 chcp 65001，运行时会把控制台切到 UTF-8，与 GBK 文件冲突！建议改成 chcp 936 或删除该行。"
    }
    if ($Target -eq 'UTF8' -and [regex]::IsMatch($t, '(?im)^\s*chcp\s+936\b')) {
        Write-Log "警告：$Path 内含 chcp 936，运行时会把控制台切到 GBK，与 UTF-8 文件冲突！建议改成 chcp 65001 或删除该行。"
    }
}

function Write-Log {
    param([string]$Message)
    $ts = Get-Date -Format 'HH:mm:ss'
    $script:logBox.AppendText("[$ts] $Message`r`n")
    $script:logBox.ScrollToCaret()
}

function Refresh-List {
    $script:listBox.BeginUpdate()
    $script:listBox.Items.Clear()
    foreach ($f in $script:files) {
        $info = Get-FileEncodingInfo -Path $f
        $script:listBox.Items.Add("$f  [$($info.Text)]")
    }
    $script:listBox.EndUpdate()
}

function Add-File {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    $ext = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
    if ($ext -ne '.bat' -and $ext -ne '.cmd') {
        Write-Log "忽略非 bat/cmd 文件：$Path"
        return
    }
    $full = (Resolve-Path -LiteralPath $Path).Path
    if (-not $script:files.Contains($full)) {
        $script:files.Add($full)
        Refresh-List
    }
}

function Convert-One {
    param([string]$Path, [string]$Target)

    $info = Get-FileEncodingInfo -Path $Path
    if ($info.Kind -eq 'ERROR') {
        Write-Log "读取失败：$Path - $($info.Text)"
        return
    }
    if ($info.Kind -eq 'UNKNOWN') {
        Write-Log "跳过（无法识别编码）：$Path"
        return
    }

    Test-ChcpConflict -Path $Path -Target $Target -Info $info

    $bytes = $info.Bytes
    $outBytes = $null
    $destText = ''

    if ($Target -eq 'GBK') {
        if ($info.Kind -eq 'GBK' -or $info.Kind -eq 'ASCII') {
            Write-Log "跳过（已是 GBK 或纯 ASCII）：$Path"
            return
        }
        $text = [System.Text.Encoding]::UTF8.GetString($bytes)
        if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1) }
        $outBytes = [System.Text.Encoding]::GetEncoding(936).GetBytes($text)
        $destText = 'GBK / ANSI (936)'
    } else {
        if ($info.Kind -eq 'UTF8' -or $info.Kind -eq 'ASCII') {
            Write-Log "跳过（已是 UTF-8 无 BOM 或纯 ASCII）：$Path"
            return
        }
        $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
        if ($info.Kind -eq 'GBK') {
            $text = [System.Text.Encoding]::GetEncoding(936).GetString($bytes)
        } else {
            $text = [System.Text.Encoding]::UTF8.GetString($bytes)
            if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1) }
        }
        $outBytes = $utf8NoBom.GetBytes($text)
        $destText = 'UTF-8 (无 BOM)'
    }

    try {
        if ($script:backup) {
            $bak = "$Path.bak"
            if (Test-Path -LiteralPath $bak) {
                $bak = "$Path.bak." + (Get-Date -Format 'yyyyMMdd-HHmmss')
            }
            Copy-Item -LiteralPath $Path -Destination $bak -Force
            Write-Log "已备份：$bak"
        }
        [System.IO.File]::WriteAllBytes($Path, $outBytes)
        Write-Log "已转换：$Path  [$($info.Text) -> $destText]"
    } catch {
        Write-Log "写入失败：$Path - $($_.Exception.Message)"
    }
}

# ---------- 界面 ----------
$form = New-Object System.Windows.Forms.Form
$form.Text = 'BAT 编码转换器  GBK(936) <-> UTF-8(无 BOM)'
$form.Size = New-Object System.Drawing.Size(780, 580)
$form.StartPosition = 'CenterScreen'
$form.MinimumSize = New-Object System.Drawing.Size(600, 460)

$tip = New-Object System.Windows.Forms.Label
$tip.Text = '把 .bat / .cmd 拖进下面的列表，或点“选择文件”。选好目标编码后点转换按钮。转换前会自动备份原文件。'
$tip.Location = New-Object System.Drawing.Point(14, 12)
$tip.Size = New-Object System.Drawing.Size(750, 36)
$form.Controls.Add($tip)

$listBox = New-Object System.Windows.Forms.ListBox
$listBox.Location = New-Object System.Drawing.Point(14, 52)
$listBox.Size = New-Object System.Drawing.Size(750, 190)
$listBox.AllowDrop = $true
$listBox.Anchor = 'Top,Left,Right'
$script:listBox = $listBox
$form.Controls.Add($listBox)

$listBox.Add_DragEnter({
    param($sender, $e)
    if ($e.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) {
        $e.Effect = [System.Windows.Forms.DragDropEffects]::Copy
    } else {
        $e.Effect = [System.Windows.Forms.DragDropEffects]::None
    }
})
$listBox.Add_DragDrop({
    param($sender, $e)
    foreach ($f in $e.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop)) { Add-File -Path $f }
})

$btnSelect = New-Object System.Windows.Forms.Button
$btnSelect.Text = '选择文件...'
$btnSelect.Location = New-Object System.Drawing.Point(14, 252)
$btnSelect.Size = New-Object System.Drawing.Size(104, 30)
$btnSelect.Add_Click({
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Multiselect = $true
    $ofd.Filter = '批处理文件 (*.bat;*.cmd)|*.bat;*.cmd|所有文件 (*.*)|*.*'
    if ($ofd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        foreach ($f in $ofd.FileNames) { Add-File -Path $f }
    }
})
$form.Controls.Add($btnSelect)

$btnRemove = New-Object System.Windows.Forms.Button
$btnRemove.Text = '移除选中'
$btnRemove.Location = New-Object System.Drawing.Point(126, 252)
$btnRemove.Size = New-Object System.Drawing.Size(90, 30)
$btnRemove.Add_Click({
    $i = $listBox.SelectedIndex
    if ($i -ge 0 -and $i -lt $script:files.Count) {
        $script:files.RemoveAt($i)
        Refresh-List
    }
})
$form.Controls.Add($btnRemove)

$btnClear = New-Object System.Windows.Forms.Button
$btnClear.Text = '清空列表'
$btnClear.Location = New-Object System.Drawing.Point(224, 252)
$btnClear.Size = New-Object System.Drawing.Size(90, 30)
$btnClear.Add_Click({
    $script:files.Clear()
    Refresh-List
})
$form.Controls.Add($btnClear)

$chkBackup = New-Object System.Windows.Forms.CheckBox
$chkBackup.Text = '转换前备份原文件 (.bak)'
$chkBackup.Location = New-Object System.Drawing.Point(332, 257)
$chkBackup.Size = New-Object System.Drawing.Size(220, 24)
$chkBackup.Checked = $true
$chkBackup.Add_CheckedChanged({ $script:backup = $chkBackup.Checked })
$form.Controls.Add($chkBackup)

$btnToGbk = New-Object System.Windows.Forms.Button
$btnToGbk.Text = '全部转为 GBK / 936'
$btnToGbk.Location = New-Object System.Drawing.Point(14, 298)
$btnToGbk.Size = New-Object System.Drawing.Size(168, 36)
$btnToGbk.Add_Click({
    if ($script:files.Count -eq 0) { Write-Log '列表为空，请先添加文件。'; return }
    Write-Log '===== 开始转换：目标 GBK / 936 ====='
    foreach ($f in $script:files) { Convert-One -Path $f -Target 'GBK' }
    Refresh-List
    Write-Log '===== 完成 ====='
})
$form.Controls.Add($btnToGbk)

$btnToUtf8 = New-Object System.Windows.Forms.Button
$btnToUtf8.Text = '全部转为 UTF-8 (无 BOM)'
$btnToUtf8.Location = New-Object System.Drawing.Point(192, 298)
$btnToUtf8.Size = New-Object System.Drawing.Size(196, 36)
$btnToUtf8.Add_Click({
    if ($script:files.Count -eq 0) { Write-Log '列表为空，请先添加文件。'; return }
    Write-Log '===== 开始转换：目标 UTF-8 (无 BOM) ====='
    foreach ($f in $script:files) { Convert-One -Path $f -Target 'UTF8' }
    Refresh-List
    Write-Log '===== 完成 ====='
})
$form.Controls.Add($btnToUtf8)

$logLabel = New-Object System.Windows.Forms.Label
$logLabel.Text = '日志：'
$logLabel.Location = New-Object System.Drawing.Point(14, 344)
$logLabel.Size = New-Object System.Drawing.Size(100, 20)
$form.Controls.Add($logLabel)

$logBox = New-Object System.Windows.Forms.RichTextBox
$logBox.Location = New-Object System.Drawing.Point(14, 364)
$logBox.Size = New-Object System.Drawing.Size(750, 170)
$logBox.ReadOnly = $true
$logBox.Anchor = 'Top,Left,Right,Bottom'
$script:logBox = $logBox
$form.Controls.Add($logBox)

# 启动时由 Bat编码转换器.bat 传入的文件路径（支持拖到 bat 启动器上）
foreach ($a in $args) { Add-File -Path $a }

Write-Log '工具已启动。支持拖放 .bat/.cmd 文件到列表中。'
[System.Windows.Forms.Application]::Run($form)
