# 宇宙銀行・成功神殿の作業用コマンド
# 使い方は bgm/tools/インストール.txt を見る

$global:UBDesk = "$HOME\Desktop"
$global:UBShinList = "$HOME\Downloads\成功神殿_音源\list.txt"
$global:UBEnc = New-Object System.Text.UTF8Encoding($false)

function _UBDur($p) { [double](ffprobe -v error -show_entries format=duration -of csv=p=0 "$p") }
function _UBLine($p) { "file '" + ($p -replace "'", "'\''") + "'" }
function _UBPath($line, $base) {
  $p = ($line -replace "^file '", "" -replace "'$", "") -replace "'\\''", "'"
  if (-not [IO.Path]::IsPathRooted($p)) { $p = Join-Path $base $p }
  $p
}
function _UBSec($hms) { if ($hms -match '^\d+:\d+$') { $hms = "0:$hms" }; [TimeSpan]::Parse($hms).TotalSeconds }  # 「34:00」のような分:秒も受け付ける

# 成功神殿：list.txt の曲をランダムに並べて、音源とIDチェック用の黒画面動画を作る
# 例）神殿音源 1028        （3時間）
#     神殿音源 1028 03:33:33
function 神殿音源 {
  param([Parameter(Mandatory)][string]$日付, [string]$長さ = "03:00:00")
  if (-not (Test-Path -LiteralPath $UBShinList)) { Write-Host "list.txt が見つかりません：$UBShinList" -ForegroundColor Red; return }
  $W = "$UBDesk\制作\神殿$日付"; New-Item -ItemType Directory -Force $W | Out-Null; Set-Location $W
  $base = Split-Path $UBShinList
  $files = Get-Content $UBShinList -Encoding UTF8 | Where-Object { $_ -match "^file " } | ForEach-Object { _UBPath $_ $base } | Where-Object { Test-Path -LiteralPath $_ }
  Write-Host "曲数：$($files.Count)" -ForegroundColor Cyan
  if ($files.Count -eq 0) { return }
  $order = $files | Get-Random -Count $files.Count
  $list = @(); $tt = @(); $t = 0; $end = _UBSec $長さ
  foreach ($f in $order) {
    $list += _UBLine $f
    $tt += "{0:hh\:mm\:ss}  {1}" -f [TimeSpan]::FromSeconds($t), (Split-Path $f -Leaf)
    $t += _UBDur $f
    if ($t -gt $end) { break }
  }
  [IO.File]::WriteAllLines("$W\order_神殿$日付.txt", $list, $UBEnc)
  [IO.File]::WriteAllLines("$W\時刻表_神殿$日付.txt", $tt, $UBEnc)
  $cut = $end - 0.5
  ffmpeg -hide_banner -loglevel error -stats -f concat -safe 0 -i "order_神殿$日付.txt" -vn -c:a aac -b:a 192k -t $cut -y "音源_神殿$日付.m4a"
  ffmpeg -hide_banner -loglevel error -stats -f lavfi -i color=black:s=1280x720:r=1 -i "音源_神殿$日付.m4a" -c:v libx264 -tune stillimage -c:a copy -shortest -movflags +faststart -y "IDチェック_神殿$日付.mp4"
  Write-Host "できました：$W" -ForegroundColor Green
  Write-Host "次：IDチェック_神殿$日付.mp4 を非公開でアップして、著作権の欄を確認" -ForegroundColor Green
}

# 成功神殿：Filmoraの書き出し（v神殿MMDD.mp4）を、テロップ後ろからくり返して延ばし、音源と合わせる
# 例）神殿完成 1028 95     （テロップが95秒で終わる場合）
function 神殿完成 {
  param([Parameter(Mandatory)][string]$日付, [Parameter(Mandatory)][int]$秒, [string]$長さ = "03:00:00")
  $W = "$UBDesk\制作\神殿$日付"; Set-Location $W
  $v = @("v神殿$日付.mp4", "v神殿$日付.mp4.mp4") | Where-Object { Test-Path -LiteralPath "$W\$_" } | Select-Object -First 1
  if (-not $v) { Write-Host "v神殿$日付.mp4 が $W にありません" -ForegroundColor Red; return }
  $a = "音源_神殿$日付.m4a"
  if (-not (Test-Path -LiteralPath "$W\$a")) { Write-Host "$a がありません（先に 神殿音源 $日付）" -ForegroundColor Red; return }
  $loop = (_UBDur "$W\$v") - $秒
  if ($loop -le 0) { Write-Host "テロップの秒数が動画より長いです" -ForegroundColor Red; return }
  $n = [math]::Ceiling((_UBSec $長さ) / $loop) + 1
  $l = @("file '$v'"); 1..$n | ForEach-Object { $l += "file '$v'"; $l += "inpoint $秒" }
  [IO.File]::WriteAllLines("$W\list_神殿$日付.txt", $l, $UBEnc)
  $cut = (_UBSec $長さ) - 0.5
  ffmpeg -hide_banner -loglevel error -stats -f concat -safe 0 -i "list_神殿$日付.txt" -i $a -map 0:v -map 1:a -c copy -t $cut -movflags +faststart -y "完成_神殿$日付.mp4"
  Write-Host "できました：$W\完成_神殿$日付.mp4" -ForegroundColor Green
}

# 宇宙銀行：IDチェック済み＋IDチェック済み金庫の曲をランダムに並べて、日ごとに音源・時刻表・order・IDチェック動画を作る
# 例）宇宙音源 1103 1104                 （それぞれ3時間33分33秒。日ごとに順番を変える）
#     宇宙音源 1102 1103 1104 -ライブ 1102 （1102は月曜ライブ用＝全曲を1回ずつの長さ）
#     宇宙音源 1107 -長さ 09:00:00          （土曜の9時間）
#     宇宙音源 1119 1120 -新曲 1116ゆったり_   （名前が「1116ゆったり_」で始まる新曲を時間で約55%混ぜる。-割合 0.6 で6割）
#     2026-11-30から：曲と曲のあいだに3秒の静かな間（-間 0 でなし）、音量は自動で5dB下げる（-音量 0 で下げない）。時刻表も間を足して計算
#     2026-12-01から：1曲ずつ、はじめ3秒フェードイン・終わり3秒フェードアウト（-フェード 0 でなし）。
#       フェード済みの曲は 制作\_フェード3秒 にためて次から使い回す（初回だけ時間がかかる。元の曲は変えない）
function 宇宙音源 {
  [CmdletBinding(PositionalBinding = $false)]
  param([Parameter(Mandatory, Position = 0, ValueFromRemainingArguments)][string[]]$日付, [string]$ライブ = "", [string]$長さ = "03:33:33", [string]$新曲 = "", [double]$割合 = 0.55, [double]$間 = 3, [double]$音量 = -5, [double]$フェード = 3)
  if ($長さ -notmatch '^\d+:\d\d:\d\d$') { Write-Host "長さは 03:33:33 の形で書いてください（いま：$長さ）" -ForegroundColor Red; return }
  $all = @(Get-ChildItem -LiteralPath "$UBDesk\IDチェック済み", "$UBDesk\IDチェック済み金庫" -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '\.(mp3|m4a|wav)$' })
  if ($all.Count -lt 10) { Write-Host "曲が $($all.Count) 曲しかありません。デスクトップの「IDチェック済み」「IDチェック済み金庫」を確認してください" -ForegroundColor Red; return }
  Write-Host "曲の長さを調べています（$($all.Count)曲）…" -ForegroundColor Cyan
  $dur = @{}; foreach ($f in $all) { $dur[$f.FullName] = _UBDur $f.FullName }
  $one = ($dur.Values | Measure-Object -Sum).Sum
  $sil = ""
  if ($間 -gt 0) {
    $sr = (ffprobe -v error -select_streams a:0 -show_entries stream=sample_rate -of csv=p=0 "$($all[0].FullName)").Trim()
    if (-not $sr) { $sr = "48000" }
    New-Item -ItemType Directory -Force "$UBDesk\制作" | Out-Null
    $sil = "$UBDesk\制作\_間_${間}秒_$sr.mp3"
    if (-not (Test-Path -LiteralPath $sil)) { ffmpeg -hide_banner -loglevel error -f lavfi -i "anullsrc=r=${sr}:cl=stereo" -t $間 -c:a libmp3lame -b:a 192k -y $sil }
    $one += $間 * $all.Count
  }
  $src = @{}; foreach ($f in $all) { $src[$f.FullName] = $f.FullName }
  if ($フェード -gt 0) {
    if (-not $sr) { $sr = (ffprobe -v error -select_streams a:0 -show_entries stream=sample_rate -of csv=p=0 "$($all[0].FullName)").Trim(); if (-not $sr) { $sr = "48000" } }
    $FD = "$UBDesk\制作\_フェード${フェード}秒b"  # 12/4：b＝曲の本当の終わりでフェードアウトする版（元の曲の長さの読み違いで音源が短くなっていたため）
    New-Item -ItemType Directory -Force $FD | Out-Null
    $k = 0
    foreach ($f in $all) {
      $out = "$FD\$($f.Directory.Name)__$($f.BaseName).mp3"
      if (-not (Test-Path -LiteralPath $out) -or (Get-Item -LiteralPath $out).LastWriteTime -lt $f.LastWriteTime) {
        $k++; Write-Host "フェードを付けています（$k）：$($f.Name)" -ForegroundColor DarkGray
        $af = "afade=t=in:st=0:d=${フェード},areverse,afade=t=in:st=0:d=${フェード},areverse"
        ffmpeg -hide_banner -loglevel error -i $f.FullName -vn -af $af -ar $sr -ac 2 -c:a libmp3lame -b:a 192k -y $out
      }
      $src[$f.FullName] = $out
    }
    # 時刻表と長さは、実際につなぐファイル（フェード後）の長さで計算する
    foreach ($f in $all) { $dur[$f.FullName] = _UBDur $src[$f.FullName] }
    $one = ($dur.Values | Measure-Object -Sum).Sum
    if ($sil) { $one += (_UBDur $sil) * $all.Count }
  }
  Write-Host ("曲数：{0}　全曲1周：{1:hh\:mm\:ss}（曲のあいだの間 {2}秒・音量 {3}dB・フェード {4}秒）" -f $all.Count, [TimeSpan]::FromSeconds($one), $間, $音量, $フェード) -ForegroundColor Cyan
  $silDur = $間; if ($sil) { $silDur = _UBDur $sil }
  foreach ($day in $日付) {
    $live = ($day -eq $ライブ)
    $W = "$UBDesk\制作\$day"; New-Item -ItemType Directory -Force $W | Out-Null; Set-Location $W
    $list = @(); $tt = @(); $t = 0
    if ($live) { $end = $one } else { $end = _UBSec $長さ }
    if ($新曲) {
      # 新曲（名前が $新曲 で始まる曲）を、時間で $割合 くらいになるように混ぜる。足りなければ新曲をくり返さず、古い曲で埋める
      $nw = @($all | Where-Object { $_.Name.StartsWith($新曲) } | Get-Random -Count 9999)
      $od = @($all | Where-Object { -not $_.Name.StartsWith($新曲) } | Get-Random -Count 9999)
      if ($nw.Count -eq 0) { Write-Host "名前が「$新曲」で始まる曲が「IDチェック済み」にありません" -ForegroundColor Red; return }
      $i = 0; $j = 0; $tn = 0
      while ($t -lt $end - 1) {
        if ($i -lt $nw.Count -and ($tn -lt $割合 * ($t + 1) -or $od.Count -eq 0)) { $f = $nw[$i]; $i++; $tn += $dur[$f.FullName] }
        elseif ($od.Count -gt 0) { $f = $od[$j % $od.Count]; $j++ }
        else { $f = $nw[$i % $nw.Count]; $i++ }
        $list += _UBLine $src[$f.FullName]
        $tt += "{0:hh\:mm\:ss}  {1}" -f [TimeSpan]::FromSeconds($t), $f.Name
        $t += $dur[$f.FullName]
        if ($sil) { $list += _UBLine $sil; $t += $silDur }
      }
      Write-Host ("$day：新曲 {0} 曲・時間で約 {1:P0}" -f [math]::Min($i, $nw.Count), ($tn / $t)) -ForegroundColor Cyan
    } else {
      $order = $all | Get-Random -Count $all.Count
      while ($t -lt $end - 1) {
        foreach ($f in $order) {
          $list += _UBLine $src[$f.FullName]
          $tt += "{0:hh\:mm\:ss}  {1}" -f [TimeSpan]::FromSeconds($t), $f.Name
          $t += $dur[$f.FullName]
          if ($sil) { $list += _UBLine $sil; $t += $silDur }
          if ($t -ge $end - 1) { break }
        }
      }
    }
    [IO.File]::WriteAllLines("$W\order_$day.txt", $list, $UBEnc)
    [IO.File]::WriteAllLines("$W\時刻表_$day.txt", $tt, $UBEnc)
    if ($live) { $cut = $end } else { $cut = $end - 0.5 }
    Write-Host "$day の音源を作っています…" -ForegroundColor Cyan
    ffmpeg -hide_banner -loglevel error -stats -f concat -safe 0 -i "order_$day.txt" -vn -af "volume=${音量}dB" -c:a aac -b:a 192k -t $cut -y "音源_$day.m4a"
    ffmpeg -hide_banner -loglevel error -stats -f lavfi -i color=black:s=1280x720:r=1 -i "音源_$day.m4a" -c:v libx264 -tune stillimage -c:a copy -shortest -movflags +faststart -y "IDチェック_$day.mp4"
    $kind = if ($live) { "ライブ用・全曲1周" } else { "長さ $長さ" }
    Write-Host "できました：$W（$kind）音源・時刻表・order・IDチェック動画" -ForegroundColor Green
  }
  Write-Host "次：各フォルダの IDチェック_〇〇.mp4 を非公開でアップして、著作権の欄を確認" -ForegroundColor Green
}

# 宇宙銀行：Filmoraの書き出し（vMMDD.mp4）を、テロップ後ろ（inpoint）からくり返して延ばし、音源と合わせる
# 例）宇宙完成 1101 102                    （inpoint 102秒・3時間33分33秒・音源は 音源_1101*.m4a のいちばん新しいもの）
#     宇宙完成 1101 102 -音源 音源_1101b.m4a  （音源を指定）
#     宇宙完成 1107 120 -長さ 09:00:00        （土曜の9時間）
#     宇宙完成 1102 106 -ライブ                （月曜ライブ用：音源1周の長さで ライブ_1102.mp4 を作る）
function 宇宙完成 {
  param([Parameter(Mandatory)][string]$日付, [Parameter(Mandatory)][int]$秒, [string]$長さ = "03:33:33", [string]$音源 = "", [string]$映像 = "", [switch]$ライブ)
  $W = "$UBDesk\制作\$日付"
  if (-not (Test-Path -LiteralPath $W)) { Write-Host "$W がありません" -ForegroundColor Red; return }
  Set-Location $W
  if ($映像) { $v = $映像 } else { $v = @("v$日付.mp4", "v$日付.mp4.mp4") | Where-Object { Test-Path -LiteralPath "$W\$_" } | Select-Object -First 1 }
  if (-not $v -or -not (Test-Path -LiteralPath "$W\$v")) { Write-Host "v$日付.mp4 が $W にありません（v$日付-1 などの名前なら -映像 v$日付-1.mp4 と付ける）" -ForegroundColor Red; return }
  if ($音源) { $a = $音源 } else { $a = Get-ChildItem -LiteralPath $W -Filter "音源_$日付*.m4a" | Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty Name }
  if (-not $a -or -not (Test-Path -LiteralPath "$W\$a")) { Write-Host "音源_$日付.m4a が $W にありません" -ForegroundColor Red; return }
  $out = "完成_$日付.mp4"
  if ($ライブ) { $長さ = "{0:hh\:mm\:ss\.ff}" -f [TimeSpan]::FromSeconds((_UBDur "$W\$a") + 0.5); $out = "ライブ_$日付.mp4" }
  Write-Host "映像：$v ／ 音源：$a ／ inpoint：$秒 秒 ／ 長さ：$長さ" -ForegroundColor Cyan
  $loop = (_UBDur "$W\$v") - $秒
  if ($loop -le 0) { Write-Host "inpointの秒数が映像より長いです" -ForegroundColor Red; return }
  $n = [math]::Ceiling((_UBSec $長さ) / $loop) + 1
  $l = @("file '$v'"); 1..$n | ForEach-Object { $l += "file '$v'"; $l += "inpoint $秒" }
  [IO.File]::WriteAllLines("$W\list$日付.txt", $l, $UBEnc)
  $cut = (_UBSec $長さ) - 0.5
  $fs = @(); if ($cut -le 4 * 3600) { $fs = @("-movflags", "+faststart") }  # 9時間は空き容量が2倍いるので外す
  ffmpeg -hide_banner -loglevel error -stats -f concat -safe 0 -i "list$日付.txt" -i $a -map 0:v -map 1:a -c copy -t $cut @fs -y $out
  Write-Host "できました：$W\$out（非公開でアップして著作権の欄を確認）" -ForegroundColor Green
}

# 素材一覧：フォルダの動画・画像の1コマを1枚に並べる（番号は 宇宙テロップ -素材 で使う）
# 例）素材一覧                       （ダウンロードの新しい順40個）
#     素材一覧 "$HOME\Desktop\素材ライブラリ"   （フォルダを指定）
function 素材一覧 {
  param([string]$フォルダ = "$HOME\Downloads", [int]$数 = 40)
  $S = "$UBDesk\素材一覧"; New-Item -ItemType Directory -Force $S | Out-Null; Remove-Item "$S\*" -ErrorAction SilentlyContinue
  $i = 0; $map = @()
  Get-ChildItem -LiteralPath $フォルダ -File -Recurse | Where-Object { $_.Extension -match '\.(mp4|mov|jpg|jpeg|png|webp)$' } | Sort-Object LastWriteTime -Descending | Select-Object -First $数 | % {
    $i++; $n = "{0:D3}" -f $i
    if ($_.Extension -match 'mp4|mov') { ffmpeg -hide_banner -loglevel error -ss 2 -i $_.FullName -frames:v 1 -vf "scale=320:180" -y "$S\$n.jpg" }
    else { ffmpeg -hide_banner -loglevel error -i $_.FullName -frames:v 1 -vf "scale=320:180:force_original_aspect_ratio=increase,crop=320:180" -y "$S\$n.jpg" }
    $map += "$n  $($_.FullName)"
  }
  [IO.File]::WriteAllLines("$S\番号と名前.txt", $map, $UBEnc)
  $rows = [math]::Ceiling($i / 8)
  ffmpeg -hide_banner -loglevel error -framerate 1 -i "$S\%03d.jpg" -vf "tile=8x$($rows)" -frames:v 1 -y "$UBDesk\素材一覧.jpg"
  Write-Host "できました：デスクトップの 素材一覧.jpg（$i 個。左上から1,2,3…の順）" -ForegroundColor Green
}

# 宇宙銀行：Filmoraを使わずに、画像＋テロップで映像を作り、そのまま完成まで作る（2026-12-28 作り直し）
# 準備）画像を 制作\MMDD\画像 か、ダウンロード・デスクトップの「MMDD〇〇」フォルダに入れる（名前順に並ぶ。順番を決めたいときは頭に01_、02_）
# 使い方）1. 宇宙テロップ 1229 -見本 -文 （テロップの文。1枚ごとに空行。行の頭に「小）」で小さい文字） → テロップ見本_1229.jpg で文字を確認
#         2. 宇宙テロップ 1229          → 映像 vテロップ_1229.mp4 と 完成_1229.mp4 まで作る
#     -試し（試し_1229.mp4 だけを作る。Filmoraの映像や完成には触らない）  -長さ 09:00:00  -秒 14（テロップ1枚の秒数）  -大きさ 140（文字。長い行は自動で小さく）  -フェード 3（画像が溶けて切りかわる秒数）
#     -素材 3,7,12（素材一覧の番号で選ぶ）  -遅く 2（動画を2倍ゆっくり）  -キラキラ 1（金色の光の粒。0でなし・2で明るく）  -動きなし（画像を動かさない）  -完成しない（映像だけ）
function _UBKira {
  # 金色のキラキラの元（白黒・60秒でつなぎ目なし）。初回だけ作って 制作\_キラキラ.mp4 にためておく
  $k = "$UBDesk\制作\_キラキラ.mp4"
  if (Test-Path -LiteralPath $k) { return $k }
  Write-Host "キラキラの元を作っています（初回だけ・数分）…" -ForegroundColor Cyan
  $g = "[0:v]format=gray,geq=lum='st(0,abs(mod(sin(X*12.9898+Y*78.233)*43758.5453,1)));if(lt(ld(0),0.0011)*between(Y,12,347),st(1,ld(0)/0.0011);(90+165*mod(ld(1)*37,1))*pow(sin(PI*N*(6+floor(ld(1)*9))/1500+ld(1)*50),4),0)',scale=1920:1080:flags=bicubic,format=gray,split[a][b];[a]gblur=sigma=1.6,lut=y='min(255,val*4)',format=gray[c];[b]gblur=sigma=9,lut=y='min(255,val*14)',format=gray[d];[c][d]blend=all_mode=screen,format=gray,scroll=vertical=-0.000666667,format=gray,format=yuv420p[v]"
  # 途中で止めても壊れたファイルが残らないよう、別名で作ってから名前を変える
  $kt = "$UBDesk\制作\_キラキラ_作成中.mp4"
  ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i "color=c=black:s=640x360:r=25:d=60" -filter_complex $g -map "[v]" -c:v libx264 -preset veryfast -crf 20 -y $kt
  if ($LASTEXITCODE -ne 0) { return "" }
  Move-Item -LiteralPath $kt $k -Force
  return $k
}
# 映像にキラキラを重ねてから、テロップを入れるフィルター（入力：0=映像 1=キラキラ 2=金色）
function _UBKiraFilter($pre, $post, $amt) { "[0:v]$pre[b];[1:v]format=gray,lut=y='min(255,val*$amt)'[m];[2:v]format=yuva420p[g];[g][m]alphamerge[sp];[b][sp]overlay=format=auto:shortest=1,$post[vo]" }
function _UBTelop($sl, $no, $ff, $tmp, $st, $en, $size) {
  # テロップ1枚分の drawtext を返す（1行ずつ中央・クリーム色＋黒ふち。長い行は自動で小さく）。$en が 0 なら出しっぱなし（見本用）
  $big = @(); $small = @(); $res = @()
  foreach ($ln in ($sl -split "\n")) { if ($ln.Trim() -match '^小[）)](.+)$') { $small += $matches[1].Trim() } elseif ($ln.Trim()) { $big += $ln.Trim() } }
  $time = ""
  if ($en -gt 0) { $time = ":alpha='if(lt(t,$($st + 1)),t-$st,if(lt(t,$($en - 1)),1,$en-t))':enable='between(t,$st,$en)'" }
  $mx = ($big | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum; if (-not $mx) { $mx = 1 }
  $fs = [math]::Min($size, [math]::Floor(1840 / $mx)); $lh = [math]::Round($fs * 1.4)
  $sfs = 0; if ($small.Count) { $sx = ($small | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum; $sfs = [math]::Min([math]::Floor($size * 0.55), [math]::Floor(1700 / $sx)) }
  $sh = [math]::Round($sfs * 1.45); $y0 = [math]::Round(540 - ($big.Count * $lh + $small.Count * $sh) / 2); $r = 0
  # 黒の太ふち → 同じ字を重ねる（12/29 字がつぶれると本人 → 太らせるのをやめた）
  $bw = [math]::Round($fs * 0.08); $bt = 0
  foreach ($tx in $big) {
    $nm = "t$($no)_$r.txt"; [IO.File]::WriteAllText("$tmp\$nm", $tx, $UBEnc)
    $pos = "x=(w-text_w)/2:y=$($y0 + $r * $lh)$time"; $r++
    $res += "drawtext=fontfile='$ff':textfile='_tmp/$nm':expansion=none:fontsize=$($fs):fontcolor=0xF7E3A8:borderw=$($bw):bordercolor=black:$pos"
    $res += "drawtext=fontfile='$ff':textfile='_tmp/$nm':expansion=none:fontsize=$($fs):fontcolor=0xF7E3A8:borderw=$($bt):bordercolor=0xF7E3A8:$pos"
  }
  $q = 0
  foreach ($tx in $small) {
    $nm = "s$($no)_$q.txt"; [IO.File]::WriteAllText("$tmp\$nm", $tx, $UBEnc)
    $pos = "x=(w-text_w)/2:y=$($y0 + $r * $lh + [math]::Round($sfs * 0.2) + $q * $sh)$time"; $q++
    $res += "drawtext=fontfile='$ff':textfile='_tmp/$nm':expansion=none:fontsize=$($sfs):fontcolor=0xF7E3A8:borderw=$([math]::Round($sfs * 0.11)):bordercolor=black:$pos"
    $res += "drawtext=fontfile='$ff':textfile='_tmp/$nm':expansion=none:fontsize=$($sfs):fontcolor=0xF7E3A8:borderw=1:bordercolor=0xF7E3A8:$pos"
  }
  $res -join ","
}
function 宇宙テロップ {
  param([Parameter(Mandatory)][string]$日付, [string]$文 = "", [int[]]$素材 = @(), [double]$秒 = 14, [double]$初め = 8, [double]$フェード = 3, [double]$遅く = 1, [string]$長さ = "03:33:33", [int]$大きさ = 140, [double]$キラキラ = 1, [switch]$見本, [switch]$試し, [switch]$完成しない, [switch]$動きなし)
  $W = "$UBDesk\制作\$日付"; New-Item -ItemType Directory -Force $W | Out-Null; Set-Location $W
  $tf = "$W\テロップ_$日付.txt"
  if ($文.Trim()) { [IO.File]::WriteAllText($tf, $文.Trim(), $UBEnc); Write-Host "テロップを保存しました：テロップ_$日付.txt" -ForegroundColor Cyan }
  if (-not (Test-Path -LiteralPath $tf)) { Write-Host "$tf がありません（-文 でテロップを渡すか、メモ帳で書いて保存）" -ForegroundColor Red; return }
  $slides = @(((Get-Content -LiteralPath $tf -Encoding UTF8 -Raw) -replace "`r", "").Trim() -split "\n\s*\n")
  # 素材を集める
  $files = @()
  if ($素材.Count -eq 0) {
    $okExt = '\.(mp4|mov|jpg|jpeg|png|webp)$'
    $dirs = @()
    if (Test-Path -LiteralPath "$W\画像") { $dirs += Get-Item -LiteralPath "$W\画像" }
    $dirs += @(Get-ChildItem "$HOME\Downloads", $UBDesk -Directory -Recurse -Depth 2 -Filter "$日付*" -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '[\\/]制作[\\/]' })
    $sd = $dirs | Where-Object { @(Get-ChildItem -LiteralPath $_.FullName -File | Where-Object { $_.Extension -match $okExt }).Count -gt 0 } | Select-Object -First 1
    if (-not $sd) { Write-Host "画像がありません。制作\$日付 の中に「画像」フォルダを作って入れてください" -ForegroundColor Red; return }
    $files = @(Get-ChildItem -LiteralPath $sd.FullName -File | Where-Object { $_.Extension -match $okExt } | Sort-Object Name | ForEach-Object { $_.FullName })
    Write-Host "素材フォルダ：$($sd.FullName)（$($files.Count) 個）" -ForegroundColor Cyan
  } else {
    $mapf = "$UBDesk\素材一覧\番号と名前.txt"; $map = @{}
    if (-not (Test-Path -LiteralPath $mapf)) { Write-Host "$mapf がありません（先に素材一覧を作る）" -ForegroundColor Red; return }
    Get-Content -LiteralPath $mapf -Encoding UTF8 | ForEach-Object { if ($_ -match '^(\d+)\s+(.+)$') { $map[[int]$matches[1]] = $matches[2] } }
    foreach ($n in $素材) {
      if (-not $map.ContainsKey($n)) { Write-Host "番号 $n が番号と名前.txt にありません" -ForegroundColor Red; return }
      $src = if ([IO.Path]::IsPathRooted($map[$n])) { $map[$n] } else { "$HOME\Downloads\$($map[$n])" }
      if (-not (Test-Path -LiteralPath $src)) { Write-Host "見つかりません：$src" -ForegroundColor Red; return }
      $files += $src
    }
  }
  $font = @("yumindb.ttf", "yumin.ttf", "msmincho.ttc") | ForEach-Object { "$env:WINDIR\Fonts\$_" } | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $font) { Write-Host "游明朝のフォントが見つかりません" -ForegroundColor Red; return }
  $ff = ($font -replace '\\', '/') -replace ':', '\:'
  $tmp = "$W\_tmp"; New-Item -ItemType Directory -Force $tmp | Out-Null; Remove-Item "$tmp\*" -ErrorAction SilentlyContinue
  $isImg = '\.(jpg|jpeg|png|webp)$'
  # 素材1つの長さ（画像＝20秒、動画＝そのまま×遅く）と、テロップが終わる時刻
  $durs = @(); foreach ($p in $files) { if ($p -match $isImg) { $durs += 20.0 } else { $durs += (_UBDur $p) * $遅く } }
  $sum = ($durs | Measure-Object -Sum).Sum
  $tele = 0.5 + $初め + ($slides.Count - 1) * $秒
  if ($sum -lt 60) { Write-Host "画像が足りません（合わせて60秒以上。画像1枚＝20秒なので、3枚以上入れてください）" -ForegroundColor Red; return }

  $kira = ""
  if ($キラキラ -gt 0) { $kira = _UBKira; if (-not $kira) { Write-Host "キラキラが作れませんでした（上の赤い文字を送ってください）" -ForegroundColor Red; return } }

  # 見本：テロップを1枚ずつ、下に来る素材の上にのせて、1枚の画像に並べる
  if ($見本) {
    $no = 0
    foreach ($sl in $slides) {
      $mid = (0.5 + $(if ($no) { $初め + ($no - 0.5) * $秒 } else { $初め / 2 })) % $sum; $k = 0
      while ($k -lt $files.Count - 1 -and $mid -ge $durs[$k]) { $mid -= $durs[$k]; $k++ }
      $no++; $seek = @(); if ($files[$k] -notmatch $isImg) { $seek = @("-ss", "$([math]::Round($mid / $遅く / 2, 2))") }
      $dt = _UBTelop $sl $no $ff $tmp 0 0 $大きさ
      $pre = "scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080,setsar=1"; $post = "$dt,scale=960:540,pad=976:556:8:8:color=white,format=yuvj420p"
      if ($kira) { $kin = @("-ss", "$($no * 5)", "-i", $kira, "-f", "lavfi", "-i", "color=c=0xFFF0B0:s=1920x1080:r=25:d=1"); $va = @("-filter_complex", (_UBKiraFilter $pre $post $キラキラ), "-map", "[vo]") }
      else { $kin = @(); $va = @("-vf", "$pre,$post") }
      ffmpeg -nostdin -hide_banner -loglevel error @seek -i $files[$k] @kin @va -frames:v 1 -q:v 2 -y ("$tmp\m{0:D3}.jpg" -f $no)
      if (-not (Test-Path -LiteralPath ("$tmp\m{0:D3}.jpg" -f $no))) { Write-Host "$no 枚目の見本が作れませんでした（上の赤い文字を送ってください）" -ForegroundColor Red; return }
    }
    $rows = [math]::Ceiling($slides.Count / 3)
    ffmpeg -nostdin -hide_banner -loglevel error -framerate 1 -i "_tmp/m%03d.jpg" -vf "tile=3x$($rows):color=white" -frames:v 1 -q:v 2 -y "テロップ見本_$日付.jpg"
    Write-Host "見本ができました：$W\テロップ見本_$日付.jpg（左上から順に $($slides.Count) 枚）" -ForegroundColor Green
    Write-Host "まだ動画は作っていません。はみ出しや画像の順番を見てください" -ForegroundColor Yellow
    if ($env:OS -eq "Windows_NT") { Invoke-Item -LiteralPath "$W\テロップ見本_$日付.jpg" }
    return
  }

  # Filmoraの書き出し（vMMDD.mp4）は上書きしない。試しは名前を分ける（2026-11-08 試しの映像が公開された失敗から）
  $outv = if ($試し) { "試し_$日付.mp4" } else { "vテロップ_$日付.mp4" }
  if (-not $試し -and -not $完成しない) {
    if (-not (Get-ChildItem -LiteralPath $W -Filter "音源_$日付*.m4a")) { Write-Host "音源_$日付.m4a が $W にありません（先に 宇宙音源 $日付）" -ForegroundColor Red; return }
    $need = [math]::Ceiling((_UBSec $長さ) * 625000 * 1.15 / 1GB); $free = [math]::Floor((Get-Item -LiteralPath $W).PSDrive.Free / 1GB)
    if ($free -lt $need) { Write-Host "パソコンの空きが足りません（空き $free GB・必要 約 $need GB）" -ForegroundColor Red; return }
  }
  if (Test-Path -LiteralPath "$W\$outv") { try { Remove-Item -LiteralPath "$W\$outv" -ErrorAction Stop } catch { Write-Host "$outv が再生中などで開いています。閉じてからもう一度どうぞ" -ForegroundColor Red; return } }
  # 1) 素材を 1920x1080・25fps にそろえる（次の素材に溶けこむ分 $フェード 秒だけ長く作る）
  $parts = @(); $k = 0
  foreach ($src in $files) {
    $o = "$tmp\{0:D3}.mp4" -f ($k + 1); $need2 = [math]::Round($durs[$k] + $フェード, 3); $k++
    Write-Host "素材 $k / $($files.Count) を準備中：$(Split-Path $src -Leaf)" -ForegroundColor Cyan
    if ($src -match $isImg) {
      # ゆっくり寄っていく動き（約15%）
      $lp = @(); $mv = "scale=3840:2160,zoompan=z='min(1+0.00026*on,1.18)':d=$([math]::Ceiling($need2 * 25)):x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s=1920x1080:fps=25"
      if ($動きなし) { $mv = "fps=25"; $lp = @("-loop", "1", "-t", "$need2") }
      ffmpeg -nostdin -hide_banner -loglevel error @lp -i $src -an -vf "scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080,$mv,setsar=1,format=yuv420p" -t $need2 -c:v libx264 -b:v 8000k -preset fast -y $o
    } else {
      # 動画は溶けこむ分だけ少しゆっくり再生する。足りないときは最後のコマで止める
      $rate = [math]::Round($遅く * $need2 / $durs[$k - 1], 4)
      ffmpeg -nostdin -hide_banner -loglevel error -i $src -an -vf "setpts=$rate*(PTS-STARTPTS),scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080,fps=25,setsar=1,format=yuv420p,tpad=stop_mode=clone:stop_duration=5" -t $need2 -c:v libx264 -b:v 8000k -preset fast -y $o
    }
    if (-not (Test-Path -LiteralPath $o)) { Write-Host "この素材が読めませんでした：$src" -ForegroundColor Red; return }
    $parts += $o
  }
  # 2) 素材を順番に溶けこませながら、テロップの終わり＋素材1周ぶんつなぐ
  #    （全体の長さ＝くり返しの頭＋1周。くり返しのつなぎ目で背景がずれない）
  $ip = [int]([math]::Ceiling($tele) + 2); $total = [math]::Round($ip + $sum, 3)
  $vin = @(); $fc = ""; $at = 0.0; $n = 0; $last = ""
  while ($at -lt $total + 0.1) {
    $m = $n % $parts.Count; $vin += @("-i", "_tmp/$(Split-Path $parts[$m] -Leaf)")
    if ($n -eq 0) { $fc = "[0:v]settb=AVTB,setpts=PTS-STARTPTS[x0];" }
    elseif ($フェード -gt 0) { $fc += "[$($n):v]settb=AVTB,setpts=PTS-STARTPTS[c$n];[$last][c$n]xfade=transition=fade:duration=$($フェード):offset=$([math]::Round($at, 3))[x$n];" }
    else { $fc += "[$($n):v]settb=AVTB,setpts=PTS-STARTPTS[c$n];[$last][c$n]concat=n=2:v=1:a=0[x$n];" }
    $last = "x$n"; $at += $durs[$m]; $n++
  }
  $f = @(); $no = 0
  foreach ($sl in $slides) { $st = 0.5 + $(if ($no) { $初め + ($no - 1) * $秒 } else { 0 }); $en = $st + $(if ($no) { $秒 } else { $初め }); $no++; $f += _UBTelop $sl $no $ff $tmp $st $en $大きさ }
  Write-Host "テロップを入れています（$($slides.Count)枚・1枚 $秒 秒）…" -ForegroundColor Cyan
  $dts = "fade=t=in:st=0:d=2," + ($f -join ",") + ",format=yuv420p[vo]"; $kin = @()
  if ($kira) {
    $kin = @("-stream_loop", "-1", "-i", $kira, "-f", "lavfi", "-i", "color=c=0xFFF0B0:s=1920x1080:r=25")
    $fc += "[$($n):v]format=gray,lut=y='min(255,val*$キラキラ)'[km];[$($n + 1):v]format=yuva420p[kg];[kg][km]alphamerge[sp];[$last][sp]overlay=format=auto:shortest=1,$dts"
  } else { $fc += "[$last]$dts" }
  [IO.File]::WriteAllText("$tmp\filter.txt", $fc, $UBEnc)
  # くり返しの頭（$ip 秒）にキーフレームを置く
  ffmpeg -nostdin -hide_banner -loglevel error -stats @vin @kin "-/filter_complex" "_tmp/filter.txt" -map "[vo]" -t $total -force_key_frames "$ip" -c:v libx264 -profile:v high -level 4.1 -b:v 5000k -preset fast -an -y $outv
  if (-not (Test-Path -LiteralPath "$W\$outv")) { Write-Host "テロップ入りの映像が作れませんでした（上の赤い文字を送ってください）" -ForegroundColor Red; return }
  Remove-Item "$tmp\*" -ErrorAction SilentlyContinue
  Write-Host "できました：$outv（テロップ終了 $tele 秒）" -ForegroundColor Green
  if ($試し) { Write-Host "これは見くらべ用です。アップしないでください" -ForegroundColor Yellow; return }
  if ($完成しない) { "次：宇宙完成 $日付 $ip -映像 $outv"; return }
  宇宙完成 $日付 $ip -長さ $長さ -映像 $outv
}

# ショート動画（縦1080x1920・約20〜25秒）をテロップと背景1枚から作る
# 準備）制作\MMDD\ショート_MMDD.txt にテロップを書く（1枚ごとに空行で区切る。行の頭に「小）」で小さい文字）
#       最後の「チャンネル登録で／毎晩、宇宙銀行の窓口へ」は自動で足す（-締めなし で足さない）
#       その前に誘導の1枚（-誘導 A／B／C／なし。指定なしはランダム。制作\ショート\誘導の記録.txt に残る）
#       背景は 制作\MMDD\ショート背景.jpg（png・webp・mp4も可）か、-背景 でファイルを指定
#       背景にフォルダ（例 制作\MMDD\ショート背景）を置く・指定すると、中のアニメーションを -切替 4 秒ごとにランダムにつなぐ
# 例）宇宙ショート 1215
#     宇宙ショート 1215 -背景 "$HOME\Downloads\1215火曜日\02.jpg"
#     背景の指定なし＝制作\MMDD\ショート背景 → なければ 素材ライブラリ\ショート背景。音の指定なし＝素材ライブラリ\ショート曲.mp3 → なければその日の音源
#     -フェード 0.6（アニメーションのつなぎ目の秒数。0でなし）  -キラキラ 1（金色の光の粒。0でなし・2で倍）  -音開始 120（音源の何秒目から使うか）  -暗さ 0.10（背景を暗くする量。0で暗くしない）  -色 0xFFD83A（文字の色。初期は黄色）  -大きさ 130（いちばん大きい文字。長い行は自動で小さく）
#     -秒 4.5（1枚の秒数）  -音源 音源_1215.m4a（指定なしは制作\MMDDの一番新しい音源。なければ無音）
function 宇宙ショート {
  param([Parameter(Mandatory)][string]$日付, [string]$背景 = "", [double]$秒 = 4.5, [string]$音源 = "", [switch]$締めなし, [string]$色 = "0xFFD83A", [int]$大きさ = 130, [double]$切替 = 4, [double]$フェード = 0.6, [double]$音開始 = 0, [double]$キラキラ = 1, [double]$暗さ = 0.10, [string]$誘導 = "ランダム")
  $W = "$UBDesk\制作\ショート"; New-Item -ItemType Directory -Force $W | Out-Null; Set-Location $W
  $DayDir = "$UBDesk\制作\$日付"
  $tf = "$W\ショート_$日付.txt"
  if (-not (Test-Path -LiteralPath $tf) -and (Test-Path -LiteralPath "$DayDir\ショート_$日付.txt")) { Move-Item -LiteralPath "$DayDir\ショート_$日付.txt" $tf }
  if (-not $背景 -and (Test-Path -LiteralPath $DayDir)) { $bg = Get-ChildItem -LiteralPath $DayDir -Filter "ショート背景*" | Sort-Object { -not $_.PSIsContainer } | Select-Object -First 1; if ($bg) { $背景 = $bg.FullName } }
  if (-not (Test-Path -LiteralPath $tf)) { Write-Host "$tf がありません。メモ帳でテロップを書いて保存してください（1枚ごとに空行で区切る）" -ForegroundColor Red; return }
  if (-not $背景) { $bg = Get-ChildItem -LiteralPath $W -Filter "ショート背景*" | Sort-Object { -not $_.PSIsContainer } | Select-Object -First 1; if ($bg) { $背景 = $bg.FullName } }
  if (-not $背景 -and (Test-Path -LiteralPath "$UBDesk\素材ライブラリ\ショート背景")) { $背景 = "$UBDesk\素材ライブラリ\ショート背景" }
  if (-not $背景 -or -not (Test-Path -LiteralPath $背景)) { Write-Host "背景がありません。制作\$日付 に「ショート背景.jpg」を置くか、-背景 でファイルを指定してください" -ForegroundColor Red; return }
  $font = @("yumindb.ttf", "yumin.ttf", "msmincho.ttc") | % { "$env:WINDIR\Fonts\$_" } | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not $font) { Write-Host "游明朝のフォントが見つかりません" -ForegroundColor Red; return }
  $ff = ($font -replace '\\', '/') -replace ':', '\:'
  $slides = @(((Get-Content -LiteralPath $tf -Encoding UTF8 -Raw) -replace "`r", "").Trim() -split "\n\s*\n")
  # 最後の誘導の1枚（A／B／C／なし。指定がなければランダム）。どれを使ったかは「誘導の記録.txt」に残す
  $yudoList = @{ "A" = "このチャンネルは`n眠りながら、潜在意識を`nそっと書きかえる場所です"; "B" = "続きは下の動画で`n今夜は、安心して`n眠りましょう"; "C" = "あなたのお金のくせ`n知っていますか？`n続きは下の動画へ" }
  $yudoKey = $誘導; if ($yudoKey -eq "ランダム") { $yudoKey = @("A", "B", "C") | Get-Random }
  if ($yudoList.ContainsKey($yudoKey)) { $slides += $yudoList[$yudoKey]; Write-Host "誘導：$yudoKey" -ForegroundColor Cyan } else { $yudoKey = "なし" }
  Add-Content -LiteralPath "$W\誘導の記録.txt" -Encoding UTF8 -Value ("ショート_{0}　誘導{1}　{2}" -f $日付, $yudoKey, (Get-Date -Format "MM/dd HH:mm"))
  if (-not $締めなし) { $slides += "チャンネル登録で`n毎晩、宇宙銀行の窓口へ" }
  $T = [math]::Round($slides.Count * $秒, 2); $N = [math]::Ceiling($T * 30)
  $tmp = "$W\_tmp_s"; New-Item -ItemType Directory -Force $tmp | Out-Null; Remove-Item "$tmp\*" -ErrorAction SilentlyContinue
  # 背景がフォルダなら、中のアニメーション・画像から $本数 本をランダムに選んで、順番につないだ背景を先に作る
  if (Test-Path -LiteralPath $背景 -PathType Container) {
    $clips = @(Get-ChildItem -LiteralPath $背景 -File | Where-Object { $_.Extension -match '^\.(mp4|mov|jpg|jpeg|png|webp)$' })
    if (-not $clips) { Write-Host "$背景 にアニメーション・画像がありません" -ForegroundColor Red; return }
    # $切替 秒ごとに切りかえる。本数が足りないときは、まぜた順でくり返す
    $need = [math]::Ceiling($T / $切替); $mix = @($clips | Get-Random -Count $clips.Count); $pick = @()
    for ($q = 0; $q -lt $need; $q++) { $pick += $mix[$q % $mix.Count] }
    $clips = $pick; $bin = @(); $fc = ""; $k = 0
    foreach ($c in $clips) {
      $seg = [math]::Round($切替 + $フェード, 3)
      # アニメーションが短いときは、くり返さずにゆっくり再生して長さを合わせる（頭に戻ると不自然なため）
      $sp = "PTS-STARTPTS"
      if ($c.Extension -match '^\.(mp4|mov)$') {
        $bin += @("-i", $c.FullName)
        $cd = [double](ffprobe -v error -show_entries format=duration -of csv=p=0 $c.FullName)
        if ($cd -gt 0 -and $cd -lt $seg) { $sp = "(PTS-STARTPTS)*" + [math]::Round($seg / $cd + 0.02, 3) }
      } else { $bin += @("-loop", "1", "-t", "$seg", "-i", $c.FullName) }
      $fc += "[$($k):v]setpts=$sp,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,fps=30,setsar=1,format=yuv420p,trim=duration=$seg,setpts=PTS-STARTPTS,settb=AVTB[v$k];"
      $k++
    }
    # アニメーションのつなぎ目はフェードで重ねる（-フェード 0 でパッと切りかえ）
    if ($k -eq 1) { $fc += "[v0]null[bgv]" }
    elseif ($フェード -gt 0) {
      $prev = "v0"
      for ($q = 1; $q -lt $k; $q++) {
        $off = [math]::Round($q * $切替, 3); $out = if ($q -eq $k - 1) { "bgv" } else { "x$q" }
        $fc += "[$prev][v$q]xfade=transition=fade:duration=$($フェード):offset=$off[$out];"; $prev = $out
      }
      $fc = $fc.TrimEnd(";")
    } else { $fc += ((0..($k - 1) | ForEach-Object { "[v$_]" }) -join "") + "concat=n=$($k):v=1:a=0[bgv]" }
    Write-Host ("背景：" + (($clips | ForEach-Object { $_.Name }) -join " → ")) -ForegroundColor Cyan
    ffmpeg -nostdin -hide_banner -loglevel error @bin -filter_complex $fc -map "[bgv]" -c:v libx264 -preset fast -b:v 8000k -pix_fmt yuv420p -y "$tmp\bg.mp4"
    if (-not (Test-Path -LiteralPath "$tmp\bg.mp4")) { Write-Host "背景をつなげませんでした（上の赤い文字を送ってください）" -ForegroundColor Red; return }
    $背景 = "$tmp\bg.mp4"
  }
  # 1) 背景を縦にする（画像＝ゆっくり寄る、動画＝くり返し）。文字が読めるよう少し暗くする
  if ($背景 -match '\.(jpg|jpeg|png|webp)$') {
    $in = @("-i", $背景)
    $bgf = "scale=2160:3840:force_original_aspect_ratio=increase,crop=2160:3840,zoompan=z='min(1+0.0006*on,1.12)':d=$($N):x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s=1080x1920:fps=30"
  } else {
    $in = @("-stream_loop", "-1", "-i", $背景)
    $bgf = "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,fps=30"
  }
  $f = @("$bgf", "eq=saturation=1.15", "drawbox=x=0:y=0:w=iw:h=ih:color=black@$($暗さ):t=fill")
  # 2) テロップ（1行ずつ中央・游明朝・クリーム色＋黒の太ふち。長い行は自動で小さく）
  $i = 0; $j = 0
  foreach ($sl in $slides) {
    $i++; $S = [math]::Round(($i - 1) * $秒, 2); $E = [math]::Round($S + $秒, 2)
    $a = "if(lt(t,$S+0.4),(t-$S)/0.4,if(lt(t,$E-0.4),1,($E-t)/0.4))"
    $big = @(); $small = @()
    foreach ($ln in ($sl -split "\n")) { if ($ln -match '^小）(.+)$') { $small += $matches[1] } elseif ($ln.Trim()) { $big += $ln.Trim() } }
    $mx = ($big | % { $_.Length } | Measure-Object -Maximum).Maximum; if (-not $mx) { $mx = 1 }
    $fs = [math]::Min($大きさ, [math]::Floor(1040 / $mx)); $lh = [math]::Round($fs * 1.4)
    $y0 = 900 - ($big.Count * $lh) / 2
    $r = 0
    foreach ($tx in $big) {
      $j++; [IO.File]::WriteAllText("$tmp\t$j.txt", $tx, $UBEnc)
      $f += "drawtext=fontfile='$ff':textfile='_tmp_s/t$j.txt':fontsize=$($fs):fontcolor=$($色):borderw=9:bordercolor=black:x=(w-text_w)/2:y=$($y0 + $r * $lh):alpha='$a':enable='between(t,$S,$E)'"
      $f += "drawtext=fontfile='$ff':textfile='_tmp_s/t$j.txt':fontsize=$($fs):fontcolor=$($色):borderw=2:bordercolor=$($色):x=(w-text_w)/2:y=$($y0 + $r * $lh):alpha='$a':enable='between(t,$S,$E)'"
      $r++
    }
    foreach ($tx in $small) {
      $j++; [IO.File]::WriteAllText("$tmp\t$j.txt", $tx, $UBEnc)
      $sfs = [math]::Min(52, [math]::Floor(980 / [math]::Max(1, $tx.Length)))
      $f += "drawtext=fontfile='$ff':textfile='_tmp_s/t$j.txt':fontsize=$($sfs):fontcolor=$($色):borderw=4:bordercolor=black:x=(w-text_w)/2:y=$($y0 + $r * $lh + 30):alpha='$a':enable='between(t,$S,$E)'"
      $r++
    }
  }
  $f += "format=yuv420p"
  $vf = $f -join ","
  # 3) 音（その日の音源の頭から。最初0.5秒・最後1.5秒フェード）
  if (-not $音源) { $m = Get-ChildItem -LiteralPath "$UBDesk\素材ライブラリ" -File -Filter "ショート曲.*" -ErrorAction SilentlyContinue | Select-Object -First 1; if ($m) { $音源 = $m.FullName } }
  if (-not $音源 -and (Test-Path -LiteralPath $DayDir)) { $m = Get-ChildItem -LiteralPath $DayDir -File -Filter "音源_$日付*.m4a" | Sort-Object LastWriteTime -Descending | Select-Object -First 1; if ($m) { $音源 = $m.FullName } }
  $ain = @(); $amap = @("-an")
  if ($音源 -and (Test-Path -LiteralPath $音源)) {
    $ain = @("-ss", "$音開始", "-i", $音源); $amap = @("-map", "$(if ($キラキラ -gt 0) { 3 } else { 1 }):a", "-af", "afade=t=in:st=0:d=0.5,afade=t=out:st=$($T - 1.5):d=1.5", "-c:a", "aac", "-b:a", "192k")
    Write-Host "音：$音源" -ForegroundColor Cyan
  } else { Write-Host "音源が見つからないので、音なしで作ります" -ForegroundColor Yellow }
  Write-Host "ショートを作っています（$($slides.Count)枚・1枚 $秒 秒・合計 $T 秒）…" -ForegroundColor Cyan
  if (Test-Path -LiteralPath "$W\ショート_$日付.mp4") { try { Remove-Item -LiteralPath "$W\ショート_$日付.mp4" -ErrorAction Stop } catch { Write-Host "ショート_$日付.mp4 が再生中などで開いているので、上書きできません。再生アプリを閉じてからもう一度どうぞ" -ForegroundColor Red; return } }
  # キラキラ（金色の光の粒がまたたく）。-キラキラ 0 でなし、2 で倍
  if ($キラキラ -gt 0) {
    $th = [math]::Round(0.002 * $キラキラ, 5)
    $kin = @("-f", "lavfi", "-i", "color=c=black:s=360x640:r=30:d=$T", "-f", "lavfi", "-i", "color=c=0xFFF0B0:s=1080x1920:r=30:d=$T")
    $fcx = "[0:v]" + ($f[0..2] -join ",") + "[b];[1:v]format=gray,geq=lum='st(0,abs(mod(sin(X*12.9898+Y*78.233)*43758.5453,1)));if(lt(ld(0),$th),255*pow(abs(sin(N*0.12+ld(0)*5000)),3),0)',scale=1080:1920:flags=bicubic,gblur=sigma=3,lut=y='min(255,val*7)'[m];[2:v]format=yuva420p[g];[g][m]alphamerge[sp];[b][sp]overlay=format=auto," + ($f[3..($f.Count - 1)] -join ",") + "[vo]"
    $vargs = @("-filter_complex", $fcx, "-map", "[vo]")
  } else { $kin = @(); $vargs = @("-map", "0:v", "-vf", $vf) }
  ffmpeg -nostdin -hide_banner -loglevel error -stats @in @kin @ain @vargs @amap -t $T -c:v libx264 -profile:v high -level 4.1 -b:v 8000k -preset fast -movflags +faststart -y "ショート_$日付.mp4"
  if (-not (Test-Path -LiteralPath "$W\ショート_$日付.mp4")) { Write-Host "作れませんでした（上の赤い文字を送ってください）" -ForegroundColor Red; return }
  Write-Host "できました：$W\ショート_$日付.mp4（$T 秒）。再生して文字がはみ出していないか見てからアップ" -ForegroundColor Green
}

# 申し立ての時刻に流れていた曲を調べる（宇宙銀行・成功神殿どちらでも）
# 例）曲探し 1020 01:25:04 01:26:44
#     曲探し 神殿1028 00:41:10
function 曲探し {
  param([Parameter(Mandatory)][string]$フォルダ, [Parameter(Mandatory, ValueFromRemainingArguments)][string[]]$時刻)
  $W = "$UBDesk\制作\$フォルダ"
  $fs = Get-ChildItem -LiteralPath $W -Filter "時刻表*.txt" | Sort-Object Name
  if (-not $fs) { Write-Host "$W に時刻表がありません" -ForegroundColor Red; return }
  # フォルダに時刻表が複数あるときは、全部を調べて表示する
  foreach ($f in $fs) {
    Write-Host "時刻表：$($f.Name)" -ForegroundColor Cyan
    $lines = Get-Content -LiteralPath $f.FullName -Encoding UTF8
    foreach ($h in $時刻) {
      $s = _UBSec $h; $hit = $null
      foreach ($line in $lines) {
        if ($line -match '^(\d\d:\d\d:\d\d)\s+(.+)$') { if ((_UBSec $matches[1]) -le $s) { $hit = $line } else { break } }
      }
      "  $h → $hit"
    }
  }
}

# チャプター MMDD [-間隔 30] [-時刻表 時刻表_1205b.txt]（2026-12-03追加）
#   時刻表から、概要欄に貼るチャプター（30分ごと・曲の始まりに合わせる）を作って表示し、チャプター_MMDD.txt に保存する
function チャプター {
  param([Parameter(Mandatory)][string]$日付, [int]$間隔 = 30, [string]$時刻表 = "")
  $W = "$UBDesk\制作\$日付"
  if ($時刻表) { $f = Get-Item -LiteralPath "$W\$時刻表" }
  else { $f = Get-ChildItem -LiteralPath $W -Filter "時刻表*.txt" | Sort-Object LastWriteTime | Select-Object -Last 1 }
  if (-not $f) { Write-Host "$W に時刻表がありません" -ForegroundColor Red; return }
  $名前 = @("はじまり｜心をゆるめる", "力がぬけていく", "深い眠りへ", "宇宙銀行の窓口で休む", "豊かさに包まれる", "静かな夜の底で", "明け方に向かって", "やさしい目覚めへ", "朝まで安心して", "つづきの眠り")
  $starts = @()
  foreach ($line in (Get-Content -LiteralPath $f.FullName -Encoding UTF8)) {
    if ($line -match '^(\d\d:\d\d:\d\d)\s+') { $starts += (_UBSec $matches[1]) }
  }
  $out = @(); $k = 0; $next = 0
  foreach ($s in $starts) {
    if ($s -ge $next) {
      $ts = [TimeSpan]::FromSeconds([math]::Floor($s))
      if ($k -eq 0) { $ts = [TimeSpan]::Zero }
      $nm = if ($k -lt $名前.Count) { $名前[$k] } else { "つづきの眠り" }
      $out += ("{0}:{1:mm\:ss} {2}" -f [int][math]::Floor($ts.TotalHours), $ts, $nm)
      $k++; $next = $k * $間隔 * 60
    }
  }
  [IO.File]::WriteAllLines("$W\チャプター_$日付.txt", $out, $UBEnc)
  Write-Host "時刻表：$($f.Name)（下をそのまま概要欄に貼る）" -ForegroundColor Cyan
  $out
}

Write-Host "宇宙銀行ツールを読み込みました（宇宙音源／宇宙完成／宇宙テロップ／宇宙ショート／素材一覧／神殿音源／神殿完成／曲探し／チャプター）" -ForegroundColor DarkYellow
