# 操作マニュアルの月次見直しを、タスクスケジューラーに登録する（最初に1回だけ。登録しなおしても大丈夫。2026-12-25 ユーザー指定）
# 実行：PowerShell で  powershell -ExecutionPolicy Bypass -File scripts\manual_update_setup.ps1
# 毎月1日 10:00（PC が切れていたら次に起動したとき）に scripts\manual_update.ps1 を動かす
# やめるとき：  Unregister-ScheduledTask -TaskName 'BESTメディア マニュアル月次見直し' -Confirm:$false
$name = 'BESTメディア マニュアル月次見直し'
$ps1 = Join-Path $PSScriptRoot 'manual_update.ps1'
$wd = Split-Path -Parent $PSScriptRoot
$ps1x = [Security.SecurityElement]::Escape($ps1)
$wdx = [Security.SecurityElement]::Escape($wd)
$start = (Get-Date -Format 'yyyy-MM-dd') + 'T10:00:00'
# 「毎月1日」は New-ScheduledTaskTrigger で作れないので XML で登録する
$xml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>操作マニュアル（全タブ）の月次見直し：作成係→別の Claude の確認係→修正係→画面に反映。記録は scripts\logs\manual_update_*.log</Description></RegistrationInfo>
  <Triggers><CalendarTrigger><StartBoundary>$start</StartBoundary><Enabled>true</Enabled>
    <ScheduleByMonth><DaysOfMonth><Day>1</Day></DaysOfMonth><Months><January/><February/><March/><April/><May/><June/><July/><August/><September/><October/><November/><December/></Months></ScheduleByMonth>
  </CalendarTrigger></Triggers>
  <Principals><Principal id="Author"><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <StartWhenAvailable>true</StartWhenAvailable><RunOnlyIfNetworkAvailable>true</RunOnlyIfNetworkAvailable>
    <ExecutionTimeLimit>PT3H</ExecutionTimeLimit><Enabled>true</Enabled>
  </Settings>
  <Actions Context="Author"><Exec><Command>powershell.exe</Command>
    <Arguments>-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "$ps1x"</Arguments>
    <WorkingDirectory>$wdx</WorkingDirectory></Exec></Actions>
</Task>
"@
Register-ScheduledTask -TaskName $name -Xml $xml -Force | Out-Null
$i = Get-ScheduledTaskInfo -TaskName $name -ErrorAction SilentlyContinue
if ($i) { Write-Host "登録しました：$name（毎月1日 10:00。次回 $($i.NextRunTime)）" }
else { Write-Host '登録できませんでした。PowerShell を開き直して、もう一度実行してください' }
Write-Host "いますぐ1回動かすとき：  Start-ScheduledTask -TaskName '$name'"
