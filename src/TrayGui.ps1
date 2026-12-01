# System Tray mode icon and dynamic context menu.

function Start-Tray {
  Ensure-Gui
  Set-JumpList
  $ni = New-Object System.Windows.Forms.NotifyIcon
  $iconPath = Get-AppIconPath
  $ni.Icon = [System.Drawing.SystemIcons]::Application
  if ($iconPath) { try { $ni.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon($iconPath) } catch {} }
  $ni.Text = T 'AppTitle'
  $menu = New-Object System.Windows.Forms.ContextMenuStrip
  $menu.Font = New-Object System.Drawing.Font((T 'UiFont'), 10)

  $menu.add_Opening({
    $m = $this
    $m.Items.Clear()
    $running = Get-RunningAccountIds
    $head = $m.Items.Add((T 'TrayOpenHeader'))
    $head.Enabled = $false
    $mainItem = $m.Items.Add($script:MainLabel + $(if ($running -contains $script:MainId) { '  ' + (T 'StatusRunning') } else { '' }))
    $mainItem.Tag = $script:MainId
    $mainItem.Image = New-AvatarImage -Hex '#10A37F' -Text 'M' -Size 20
    $mainItem.add_Click({ try { Start-Account $this.Tag } catch { Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error' } })
    foreach ($a in (Get-Config).accounts) {
      $init = if ($a.display -and $a.display.Length -gt 0) { $a.display.Substring(0, 1).ToUpper() } else { '?' }
      $it = $m.Items.Add($a.display + $(if ($running -contains $a.id) { '  ' + (T 'StatusRunning') } else { '' }))
      $it.Tag = $a.id
      $it.Image = New-AvatarImage -Hex $a.color -Text $init -Size 20
      $it.add_Click({ try { Start-Account $this.Tag } catch { Show-Message $_.Exception.Message (T 'ErrorTitle') 'Error' } })
    }
    [void]$m.Items.Add('-')
    $add = $m.Items.Add((T 'BtnAddAccount'))
    $add.add_Click({ Invoke-AddAccountFlow | Out-Null })
    $pick = $m.Items.Add((T 'TrayOpenSwitcher'))
    $pick.add_Click({ Show-Picker })
    [void]$m.Items.Add('-')
    $quit = $m.Items.Add((T 'TrayExit'))
    $quit.add_Click({ [System.Windows.Forms.Application]::Exit() })
  })

  $ni.ContextMenuStrip = $menu
  $ni.add_MouseClick({ param($s, $e) if ($e.Button -eq 'Left') { Show-Picker } })
  $ni.Visible = $true
  Write-Log 'tray started'
  try {
    [System.Windows.Forms.Application]::Run((New-Object System.Windows.Forms.ApplicationContext))
  } finally {
    $ni.Visible = $false
    $ni.Dispose()
  }
}
