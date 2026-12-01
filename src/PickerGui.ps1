# WinForms Account Picker window and interactive Add Account flow.

function New-AvatarImage {
  param([string]$Hex, [string]$Text, [int]$Size = 28)
  Ensure-Gui
  $bmp = New-Object System.Drawing.Bitmap($Size, $Size)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
  $color = [System.Drawing.ColorTranslator]::FromHtml($Hex)
  $brush = New-Object System.Drawing.SolidBrush($color)
  $g.FillEllipse($brush, 0, 0, $Size - 1, $Size - 1)
  $font = New-Object System.Drawing.Font((T 'UiFont'), [float]($Size * 0.45), [System.Drawing.FontStyle]::Bold)
  $fmt = New-Object System.Drawing.StringFormat
  $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'
  $rect = New-Object System.Drawing.RectangleF(0, 0, $Size, $Size)
  $g.DrawString($Text, $font, [System.Drawing.Brushes]::White, $rect, $fmt)
  $g.Dispose()
  return $bmp
}

function Invoke-AddAccountFlow {
  Ensure-Gui
  $name = Show-InputDialog -Prompt (T 'AddPrompt') -Title (T 'AddTitle')
  if ([string]::IsNullOrWhiteSpace($name)) { return $null }
  # Mode selection: Isolated (simultaneous running / separate projects) vs Full-share (one at a time / shared projects)
  $shared = Ask-YesNo (T 'ModePrompt' @($name)) (T 'ModeTitle')
  try {
    $acc = Add-Account -Display $name -Shared:$shared
  } catch {
    Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error'
    return $null
  }
  if ($acc.mode -eq 'shared') {
    if (Ask-YesNo (T 'AddedSharedPrompt' @($acc.display))) {
      try { Start-Account $acc.id } catch { Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error' }
    }
  } else {
    if (Ask-YesNo (T 'AddedIsolatedPrompt' @($acc.display))) {
      try { Start-Account $acc.id } catch { Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error' }
    }
  }
  return $acc
}

function Show-Picker {
  Ensure-Gui
  Set-JumpList

  $uiFont = T 'UiFont'
  $form = New-Object System.Windows.Forms.Form
  $form.Text = T 'AppTitle'
  $form.StartPosition = 'CenterScreen'
  $form.FormBorderStyle = 'FixedDialog'
  $form.MaximizeBox = $false
  $form.MinimizeBox = $false
  $form.ShowInTaskbar = $true
  $form.KeyPreview = $true
  # Do not keep permanently on top (can hide child dialogs). Bring to front once on show.
  $form.add_Shown({ $this.Activate(); $this.TopMost = $true; $this.TopMost = $false; $this.BringToFront() })
  $form.AutoSize = $true
  $form.AutoSizeMode = 'GrowAndShrink'
  $form.Font = New-Object System.Drawing.Font($uiFont, 10)
  $form.BackColor = [System.Drawing.Color]::White
  $form.Padding = New-Object System.Windows.Forms.Padding(12)
  $iconPath = Get-AppIconPath
  if ($iconPath) { try { $form.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon($iconPath) } catch {} }

  $script:PickerForm = $form

  $header = New-Object System.Windows.Forms.Label
  $header.Text = T 'PickerHeader'
  $header.Font = New-Object System.Drawing.Font($uiFont, 12, [System.Drawing.FontStyle]::Bold)
  $header.AutoSize = $true
  $header.Margin = New-Object System.Windows.Forms.Padding(4, 0, 4, 8)

  $panel = New-Object System.Windows.Forms.FlowLayoutPanel
  $panel.FlowDirection = 'TopDown'
  $panel.WrapContents = $false
  $panel.AutoSize = $true
  $panel.AutoSizeMode = 'GrowAndShrink'
  $script:PickerPanel = $panel

  $footer = New-Object System.Windows.Forms.FlowLayoutPanel
  $footer.FlowDirection = 'LeftToRight'
  $footer.AutoSize = $true
  $footer.Margin = New-Object System.Windows.Forms.Padding(0, 8, 0, 0)

  $btnAdd = New-Object System.Windows.Forms.Button
  $btnAdd.Text = T 'BtnAddAccount'
  $btnAdd.AutoSize = $true
  $btnAdd.Height = 34
  $btnAdd.FlatStyle = 'System'
  $btnAdd.add_Click({ if (Invoke-AddAccountFlow) { Update-PickerRows } })

  $btnMenu = New-Object System.Windows.Forms.Button
  $btnMenu.Text = T 'BtnSettings'
  $btnMenu.AutoSize = $true
  $btnMenu.Height = 34
  $btnMenu.FlatStyle = 'System'
  $menu = New-Object System.Windows.Forms.ContextMenuStrip
  [void]$menu.Items.Add((T 'MenuCreateShortcuts'), $null, {
    try { New-PickerShortcuts | Out-Null; Show-Message (T 'MsgShortcutsCreated') }
    catch { Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error' }
  })
  [void]$menu.Items.Add((T 'MenuRunTray'), $null, {
    Start-Process -FilePath (Get-PowerShellExe) -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Tray{1}' -f $script:ScriptPath, (Get-ChildLangArg))
  })
  [void]$menu.Items.Add((T 'MenuAutoStartTray'), $null, {
    try { Install-TrayAutoStart | Out-Null; Show-Message (T 'MsgAutoStartAdded') }
    catch { Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error' }
  })
  [void]$menu.Items.Add('-')
  [void]$menu.Items.Add((T 'MenuOpenDataFolder'), $null, {
    New-Item -ItemType Directory -Force -Path $script:Root | Out-Null
    Start-Process explorer.exe $script:Root
  })
  [void]$menu.Items.Add((T 'MenuShowDiagnose'), $null, {
    Start-Process -FilePath (Get-PowerShellExe) -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -NoExit -File "{0}" -Diagnose{1}' -f $script:ScriptPath, (Get-ChildLangArg))
  })
  $btnMenu.add_Click({ $menu.Show($btnMenu, (New-Object System.Drawing.Point(0, $btnMenu.Height))) })

  $footer.Controls.Add($btnAdd)
  $footer.Controls.Add($btnMenu)

  $outer = New-Object System.Windows.Forms.FlowLayoutPanel
  $outer.FlowDirection = 'TopDown'
  $outer.WrapContents = $false
  $outer.AutoSize = $true
  $outer.AutoSizeMode = 'GrowAndShrink'
  $outer.Controls.Add($header)
  $outer.Controls.Add($panel)
  $outer.Controls.Add($footer)
  $form.Controls.Add($outer)

  $form.add_KeyDown({ param($s, $e) if ($e.KeyCode -eq 'Escape') { $script:PickerForm.Close() } })

  Update-PickerRows
  [void]$form.ShowDialog()
  $form.Dispose()
}

function Update-PickerRows {
  $panel = $script:PickerPanel
  $panel.SuspendLayout()
  $panel.Controls.Clear()
  $running = Get-RunningAccountIds
  $cfg = Get-Config

  $rows = @()
  $rows += [pscustomobject]@{ id = $script:MainId; display = $script:MainLabel; color = '#10A37F'; initial = 'M'; mode = 'isolated' }
  foreach ($a in $cfg.accounts) {
    $m = if ($a.PSObject.Properties.Name -contains 'mode') { $a.mode } else { 'isolated' }
    $init = if ($a.display -and $a.display.Length -gt 0) { $a.display.Substring(0, 1).ToUpper() } else { '?' }
    $rows += [pscustomobject]@{ id = $a.id; display = $a.display; color = $a.color; initial = $init; mode = $m }
  }

  foreach ($r in $rows) {
    $btn = New-Object System.Windows.Forms.Button
    $isRunning = ($running -contains $r.id)
    $badge = $(if ($r.mode -eq 'shared') { '  ' + (T 'SharedBadge') } else { '' })
    $btn.Text = '   ' + $r.display + $badge + $(if ($isRunning) { '   ' + (T 'StatusRunning') } else { '' })
    $btn.Tag = $r.id
    $btn.Width = 400
    $btn.Height = 46
    $btn.TextAlign = 'MiddleLeft'
    $btn.ImageAlign = 'MiddleLeft'
    $btn.TextImageRelation = 'ImageBeforeText'
    $btn.Image = New-AvatarImage -Hex $r.color -Text $r.initial
    $btn.Padding = New-Object System.Windows.Forms.Padding(10, 0, 0, 0)
    $btn.FlatStyle = 'Flat'
    $btn.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(225, 225, 225)
    $btn.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(243, 244, 246)
    $btn.BackColor = [System.Drawing.Color]::White
    $btn.Cursor = [System.Windows.Forms.Cursors]::Hand
    $btn.Margin = New-Object System.Windows.Forms.Padding(4, 3, 4, 3)
    if ($isRunning) { $btn.ForeColor = [System.Drawing.Color]::FromArgb(16, 163, 127) }

    $btn.add_Click({
      try {
        Start-Account $this.Tag
        $script:PickerForm.Close()
      } catch { Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error' }
    })

    if ($r.id -ne $script:MainId) {
      $cm = New-Object System.Windows.Forms.ContextMenuStrip
      $cm.Tag = $r.id
      if ($r.mode -eq 'shared') {
        $miSave = $cm.Items.Add((T 'CtxSaveAuth'))
        $miSave.Tag = $r.id
        $miSave.add_Click({
          $acc = Find-Account $this.Tag
          if (Ask-YesNo (T 'ConfirmSaveAuth' @($acc.display))) {
            try { Save-CurrentAuthToAccount $acc; Show-Message (T 'MsgSavedAuth' @($acc.display)) }
            catch { Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error' }
          }
        })
        [void]$cm.Items.Add('-')
      }
      $mi1 = $cm.Items.Add((T 'CtxCreateShortcut'))
      $mi1.Tag = $r.id
      $mi1.add_Click({
        try { New-AccountShortcut -Account (Find-Account $this.Tag) | Out-Null; Show-Message (T 'MsgAccountShortcutCreated') }
        catch { Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error' }
      })
      $mi2 = $cm.Items.Add((T 'CtxRename'))
      $mi2.Tag = $r.id
      $mi2.add_Click({
        $acc = Find-Account $this.Tag
        $n = Show-InputDialog -Prompt (T 'RenamePrompt') -Title (T 'RenameTitle') -Default $acc.display
        if (-not [string]::IsNullOrWhiteSpace($n)) {
          try { Rename-Account $this.Tag $n; Update-PickerRows }
          catch { Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error' }
        }
      })
      $mi3 = $cm.Items.Add((T 'CtxDelete'))
      $mi3.Tag = $r.id
      $mi3.add_Click({
        $acc = Find-Account $this.Tag
        if (Ask-YesNo (T 'ConfirmDelete' @($acc.display))) {
          try { Remove-Account $this.Tag; Update-PickerRows }
          catch { Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error' }
        }
      })
      $btn.ContextMenuStrip = $cm
    }
    $panel.Controls.Add($btn)
  }

  $hint = New-Object System.Windows.Forms.Label
  $hint.Text = T 'PickerHint'
  $hint.AutoSize = $true
  $hint.ForeColor = [System.Drawing.Color]::Gray
  $hint.Font = New-Object System.Drawing.Font((T 'UiFont'), 8.5)
  $hint.Margin = New-Object System.Windows.Forms.Padding(6, 6, 4, 0)
  $panel.Controls.Add($hint)

  $panel.ResumeLayout()
}
