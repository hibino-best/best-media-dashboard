# 操作マニュアルの月1回の見直し（2026-11-05 ユーザー指定：タスクスケジューラー＋claude -p）
# 2026-12-25 ユーザー指定：すべてのタブが対象（webapp/manuals/index.json）。作成係のあと、必ず別の Claude（確認係）がチェックし、修正係が直してから反映する
# 毎月1日にタスクスケジューラー「BESTメディア マニュアル月次見直し」から実行（登録は scripts\manual_update_setup.ps1 を1回だけ）
#  1) 作成係（claude -p、manual_update_prompt.md）：前回の Ver からの変更を見て、関係するマニュアルだけ直す・新しいタブは作る → scripts\logs\manual_changed.txt
#  2) 確認係（別の claude -p、読むだけ、manual_review_prompt.md）：コードと突き合わせて指摘 → scripts\logs\manual_review.md
#  3) 修正係（claude -p、manual_fix_prompt.md）：正しい指摘だけ直す
#  4) push_manuals.js で画面に反映（Firestore manuals/<key>。デプロイ不要。ただし新しいタブを足した月は index.json・app.js が変わるのでデプロイが必要）→ last_update.json を更新
# どの段でも失敗したら last_update.json を更新せずに止める（翌月にもう一度その範囲を見直す）
# 機能が変わっていなければマニュアルは更新しない。結果は scripts\logs\manual_update_YYYYMMDD.log に残る
$ErrorActionPreference = 'Continue'
$OutputEncoding = New-Object System.Text.UTF8Encoding $false   # 外部プログラム（claude）に日本語と「"」をそのまま渡す（2026-11-16 AIエラーチェッカーの指摘 #2・#3）
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$node = 'C:\Program Files\nodejs\node.exe'
$claude = "$env:USERPROFILE\.local\bin\claude.exe"
$logDir = Join-Path $PSScriptRoot 'logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
$log = Join-Path $logDir ('manual_update_' + (Get-Date -Format 'yyyyMMdd') + '.log')
$changed = Join-Path $logDir 'manual_changed.txt'
$review = Join-Path $logDir 'manual_review.md'
function Log($m) { "$(Get-Date -Format 'yyyy-MM-dd HH:mm') $m" | Out-File $log -Encoding utf8 -Append }
function Read-PromptFile($f) { Get-Content (Join-Path $PSScriptRoot $f) -Raw -Encoding utf8 }
if (-not (Test-Path $claude)) { "$(Get-Date -Format 'yyyy-MM-dd HH:mm') claude.exe が見つかりません（$claude）。何もせずに終了" | Out-File $log -Encoding utf8 -Append; exit 1 }
'' | Out-File $changed -Encoding utf8
'' | Out-File $review -Encoding utf8
Log '=== 開始 ==='
# 1) 作成係
Log '--- 1) 作成係 ---'
(Read-PromptFile 'manual_update_prompt.md') | & $claude -p `
  --permission-mode acceptEdits `
  --allowedTools "Read" "Grep" "Glob" "Edit" "Write" `
  2>&1 | Out-File $log -Encoding utf8 -Append
$code = $LASTEXITCODE; Log "作成係 終了コード $code"
# 作成係が失敗したら、Ver を進めずに止める（その月の変更を来月も見直せるように）
if ($code -ne 0) { Log '作成係が失敗したため、確認・反映をせず終了（last_update.json は更新しない）'; exit 1 }
$lines = @(Get-Content $changed -Encoding utf8 | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$keys = @($lines | Where-Object { $_ -match '^[a-z0-9-]+$' })
$skip = @($lines | Where-Object { $_ -notmatch '^[a-z0-9-]+$' }); if ($skip.Count -gt 0) { Log ('manual_changed.txt の読めない行：' + ($skip -join ' / ')) }
if ($keys.Count -gt 0) {
  # 2) 確認係（別の Claude。読むだけ）
  Log ('--- 2) 確認係（対象：' + ($keys -join ' ') + '） ---')
  (Read-PromptFile 'manual_review_prompt.md') | & $claude -p --allowedTools "Read" "Grep" "Glob" 2>&1 | Out-File $review -Encoding utf8
  $code = $LASTEXITCODE; Log "確認係 終了コード $code（指摘は scripts\logs\manual_review.md）"
  Get-Content $review -Encoding utf8 | Out-File $log -Encoding utf8 -Append
  # 別の Claude の確認ができなかったら反映しない（2026-12-25 ユーザー指定：必ず確認してから出す）
  if ($code -ne 0 -or -not (Select-String -Path $review -Pattern '^## ' -Quiet)) { Log '確認係の結果がないため、反映せず終了（last_update.json は更新しない。直したマニュアルはファイルに残っている）'; exit 1 }
  # 3) 修正係
  Log '--- 3) 修正係 ---'
  (Read-PromptFile 'manual_fix_prompt.md') | & $claude -p `
    --permission-mode acceptEdits `
    --allowedTools "Read" "Grep" "Glob" "Edit" `
    2>&1 | Out-File $log -Encoding utf8 -Append
  $code = $LASTEXITCODE; Log "修正係 終了コード $code"
  if ($code -ne 0) { Log '修正係が失敗したため、反映せず終了（last_update.json は更新しない）'; exit 1 }
  # 4) 画面に反映
  Log '--- 4) 反映 ---'
  & $node (Join-Path $PSScriptRoot 'push_manuals.js') @keys 2>&1 | Out-File $log -Encoding utf8 -Append
  if ($LASTEXITCODE -ne 0) { Log '反映できませんでした（gcloud のログインを確認：gcloud auth login --force）。last_update.json は更新しません'; exit 1 }
} else { Log '直したマニュアルはありません' }
$ver = (& $node -e "process.stdout.write(require('./webapp/system-map.json').version)")
$j = @{ version = $ver; date = (Get-Date -Format 'yyyy-MM-dd'); updated = $keys; note = ('月次見直し（作成→別の Claude で確認→修正）。直したもの ' + $keys.Count + '件') } | ConvertTo-Json -Compress
$j | Out-File (Join-Path $root 'webapp\manuals\last_update.json') -Encoding utf8
Log "=== 終了（Ver $ver、直したもの $($keys.Count)件） ==="
