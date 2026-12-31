#requires -version 5.1
# 교실 PC 정리 도우미
# 교실을 옮기기 전에: 새 계정을 만들고, 새 계정으로 로그인한 뒤, 예전 계정(자료 포함)을 지웁니다.
# 지우는 대상은 항상 화면에 보여 주고, 계정 이름을 직접 입력해야만 삭제합니다.

$ErrorActionPreference = 'Stop'
try { $Host.UI.RawUI.WindowTitle = '교실 PC 정리 도우미' } catch { }

# ───────────────────────── 화면 출력 도우미 ─────────────────────────
function Write-Rule { Write-Host ('─' * 60) -ForegroundColor DarkGray }
function Write-Head($text) { Write-Host ''; Write-Rule; Write-Host (' ' + $text) -ForegroundColor Cyan; Write-Rule }
function Write-Ok($text) { Write-Host ('  [확인] ' + $text) -ForegroundColor Green }
function Write-Warn($text) { Write-Host ('  [주의] ' + $text) -ForegroundColor Yellow }
function Write-Bad($text) { Write-Host ('  [중단] ' + $text) -ForegroundColor Red }
function Write-Info($text) { Write-Host ('  ' + $text) }

function Read-YesNo($question) {
    while ($true) {
        $a = (Read-Host ('  ' + $question + ' (y/n)')).Trim().ToLower()
        if ($a -eq 'y' -or $a -eq 'yes' -or $a -eq 'ㅛ') { return $true }
        if ($a -eq 'n' -or $a -eq 'no' -or $a -eq 'ㅜ') { return $false }
        Write-Info 'y 또는 n 으로 답해 주세요.'
    }
}

function Wait-Enter { Write-Host ''; [void](Read-Host '  엔터를 누르면 메뉴로 돌아갑니다') }

function Format-Size($bytes) {
    $b = [double]$bytes
    if ($b -ge 1GB) { return ('{0:N1} GB' -f ($b / 1GB)) }
    if ($b -ge 1MB) { return ('{0:N0} MB' -f ($b / 1MB)) }
    return ('{0:N0} KB' -f ($b / 1KB))
}

function Get-FolderStat($path, [switch]$IncludeHidden) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return $null }
    if ($IncludeHidden) {
        $files = Get-ChildItem -LiteralPath $path -Recurse -File -Force -ErrorAction SilentlyContinue
    } else {
        $files = Get-ChildItem -LiteralPath $path -Recurse -File -ErrorAction SilentlyContinue
    }
    $m = $files | Measure-Object -Property Length -Sum
    $sum = 0
    if ($m -and $m.Sum) { $sum = [double]$m.Sum }
    $count = 0
    if ($m) { $count = [int]$m.Count }
    return [pscustomobject]@{ Count = $count; Bytes = $sum }
}

# ───────────────────────── 지금 상태 파악 ─────────────────────────
$script:Identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$script:MySid = $script:Identity.User.Value
$script:MyName = $script:Identity.Name
$script:IsAdmin = ([Security.Principal.WindowsPrincipal]$script:Identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

# 실제로 화면에 로그인해 있는 사람(관리자 암호를 빌려 실행한 경우 실행 계정과 다를 수 있음)
$script:ConsoleName = $null
$script:ConsoleSid = $null
try {
    $script:ConsoleName = (Get-CimInstance -ClassName Win32_ComputerSystem).UserName
    if ($script:ConsoleName) {
        $script:ConsoleSid = (New-Object Security.Principal.NTAccount($script:ConsoleName)).Translate([Security.Principal.SecurityIdentifier]).Value
    }
} catch { }
$script:Mismatch = ($script:ConsoleSid -and ($script:ConsoleSid -ne $script:MySid))

function Get-ShortName($fullName) {
    if (-not $fullName) { return '' }
    $i = $fullName.LastIndexOf('\')
    if ($i -ge 0) { return $fullName.Substring($i + 1) }
    return $fullName
}

function Get-UserProfiles {
    $list = @()
    $profiles = Get-CimInstance -ClassName Win32_UserProfile | Where-Object { (-not $_.Special) -and ($_.SID -like 'S-1-5-21-*') }
    foreach ($p in $profiles) {
        $name = $null
        try { $name = (New-Object Security.Principal.SecurityIdentifier($p.SID)).Translate([Security.Principal.NTAccount]).Value } catch { }
        $rid = 0
        try { $rid = [int](($p.SID -split '-')[-1]) } catch { }
        $list += [pscustomobject]@{
            SID     = $p.SID
            Rid     = $rid
            Name    = $name
            Short   = (Get-ShortName $name)
            Path    = $p.LocalPath
            Loaded  = [bool]$p.Loaded
            Raw     = $p
        }
    }
    return $list
}

function Get-KnownFolders {
    $downloads = $null
    try { $downloads = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path } catch { }
    if (-not $downloads) { $downloads = Join-Path $env:USERPROFILE 'Downloads' }
    return @(
        @{ Label = '바탕 화면'; Path = [Environment]::GetFolderPath('Desktop') },
        @{ Label = '문서';      Path = [Environment]::GetFolderPath('MyDocuments') },
        @{ Label = '다운로드';  Path = $downloads },
        @{ Label = '사진';      Path = [Environment]::GetFolderPath('MyPictures') },
        @{ Label = '동영상';    Path = [Environment]::GetFolderPath('MyVideos') },
        @{ Label = '음악';      Path = [Environment]::GetFolderPath('MyMusic') }
    )
}

function Get-CertFolders {
    $candidates = @(
        (Join-Path $env:SystemDrive 'GPKI'),
        (Join-Path $env:ProgramFiles 'NPKI')
    )
    if (${env:ProgramFiles(x86)}) { $candidates += (Join-Path ${env:ProgramFiles(x86)} 'NPKI') }
    return @($candidates | Where-Object { Test-Path -LiteralPath $_ })
}

function Get-OtherDrives {
    return @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' | Where-Object { $_.DeviceID -ne $env:SystemDrive })
}

function Get-OrphanRecycleBins {
    # 이미 지운 계정의 휴지통 폴더(드라이브마다 따로 남음)
    $activeSids = @(Get-CimInstance -ClassName Win32_UserProfile | ForEach-Object { $_.SID })
    $found = @()
    $drives = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3')
    foreach ($d in $drives) {
        $bin = $d.DeviceID + '\$Recycle.Bin'
        if (-not (Test-Path -LiteralPath $bin)) { continue }
        $dirs = Get-ChildItem -LiteralPath $bin -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'S-1-5-21-*' }
        foreach ($dir in $dirs) {
            if ($activeSids -notcontains $dir.Name) { $found += $dir.FullName }
        }
    }
    return $found
}

function Get-RootExtras {
    # C 드라이브 바로 아래에서 윈도우 기본 폴더가 아닌 것
    $standard = @('Windows', 'Program Files', 'Program Files (x86)', 'ProgramData', 'Users', 'PerfLogs', 'GPKI',
                  'Recovery', 'System Volume Information', 'Documents and Settings', 'Intel', 'AMD', 'NVIDIA',
                  'Drivers', 'MSOCache', 'OneDriveTemp', 'inetpub', 'Windows.old', 'SWSetup', 'hp', 'Dell', 'Config.Msi')
    return @(Get-ChildItem -LiteralPath ($env:SystemDrive + '\') -ErrorAction SilentlyContinue | Where-Object { $standard -notcontains $_.Name })
}

function Get-ShadowCount {
    # 복원 지점(섀도 복사본) 개수. 확인하지 못하면 -1
    try { return @(Get-CimInstance -ClassName Win32_ShadowCopy -ErrorAction Stop).Count } catch { return -1 }
}

# ───────────────────────── 계정 밖에 남는 것 보여 주기 ─────────────────────────
function Show-Leftovers {
    Write-Head '계정을 지워도 PC에 남는 것'

    Write-Host ''
    Write-Host ' ① 인증서 폴더' -ForegroundColor White
    $certs = Get-CertFolders
    if ($certs.Count -eq 0) {
        Write-Ok '인증서 폴더(C:\GPKI 등)가 없습니다.'
    } else {
        foreach ($c in $certs) {
            $st = Get-FolderStat $c -IncludeHidden
            Write-Warn ("{0}  (파일 {1}개)" -f $c, $st.Count)
        }
        Write-Info '→ 인증서는 새 교실 PC나 USB로 옮긴 뒤, 이 PC에서는 지워 주세요.'
    }

    Write-Host ''
    Write-Host ' ② C 드라이브 바로 아래에 직접 만든 폴더·파일' -ForegroundColor White
    $rootItems = @(Get-RootExtras)
    if ($rootItems.Count -eq 0) {
        Write-Ok '눈에 띄는 폴더·파일이 없습니다.'
    } else {
        foreach ($it in $rootItems) { Write-Warn $it.FullName }
        Write-Info '→ 프로그램이 만든 폴더일 수도 있습니다. 내 자료가 든 폴더만 골라 직접 지워 주세요.'
    }

    Write-Host ''
    Write-Host ' ③ D 드라이브 등 다른 드라이브' -ForegroundColor White
    $others = Get-OtherDrives
    if ($others.Count -eq 0) {
        Write-Ok '다른 드라이브가 없습니다.'
    } else {
        foreach ($d in $others) {
            $items = @(Get-ChildItem -LiteralPath ($d.DeviceID + '\') -ErrorAction SilentlyContinue)
            Write-Warn ("{0} 드라이브 - 바로 아래 항목 {1}개" -f $d.DeviceID, $items.Count)
            $items | Select-Object -First 15 | ForEach-Object { Write-Info ('     ' + $_.Name) }
            if ($items.Count -gt 15) { Write-Info ('     … 외 {0}개' -f ($items.Count - 15)) }
        }
        Write-Info '→ 다른 드라이브는 계정을 지워도 그대로 남습니다. 탐색기에서 직접 확인하고 지워 주세요.'
    }

    Write-Host ''
    Write-Host ' ④ 모든 계정이 함께 쓰는 공용 폴더' -ForegroundColor White
    $publicFound = $false
    foreach ($sub in @('Desktop', 'Documents', 'Downloads', 'Pictures', 'Videos')) {
        $pp = Join-Path $env:PUBLIC $sub
        if (-not (Test-Path -LiteralPath $pp)) { continue }
        $files = @(Get-ChildItem -LiteralPath $pp -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -ne '.lnk' -and $_.Extension -ne '.url' })
        if ($files.Count -gt 0) {
            $publicFound = $true
            Write-Warn ("{0}  (바로가기 아닌 파일 {1}개)" -f $pp, $files.Count)
        }
    }
    if (-not $publicFound) { Write-Ok '공용 폴더에 남은 파일이 없습니다.' }

    Write-Host ''
    Write-Host ' ⑤ 지운 계정의 휴지통' -ForegroundColor White
    $bins = @(Get-OrphanRecycleBins)
    if ($bins.Count -eq 0) {
        Write-Ok '지운 계정의 휴지통이 남아 있지 않습니다.'
    } else {
        foreach ($b in $bins) { Write-Warn $b }
        Write-Info '→ 메뉴 4에서 비울 수 있습니다.'
    }

    Write-Host ''
    Write-Host ' ⑥ 복원 지점 (탐색기의 [이전 버전])' -ForegroundColor White
    $shadow = Get-ShadowCount
    if ($shadow -eq 0) {
        Write-Ok '복원 지점이 없습니다.'
    } elseif ($shadow -gt 0) {
        Write-Warn ('복원 지점 {0}개 - 지운 파일이 [이전 버전]으로 되살아날 수 있습니다.' -f $shadow)
        Write-Info '→ 예전 계정을 지운 뒤 메뉴 4에서 지울 수 있습니다.'
    } else {
        Write-Info '복원 지점은 확인하지 못했습니다. (제어판 > 시스템 > 시스템 보호에서 확인)'
    }
}

# ───────────────────────── 1. 떠나기 전 점검 ─────────────────────────
function Invoke-Check {
    Write-Head ('1. 떠나기 전 점검 - 지금 계정: ' + $script:MyName)
    Write-Info '아래 폴더는 계정을 지우면 함께 사라집니다. 필요한 것은 먼저 옮겨 두세요.'
    Write-Info '(계산에 시간이 조금 걸릴 수 있습니다)'
    Write-Host ''
    foreach ($f in (Get-KnownFolders)) {
        $st = Get-FolderStat $f.Path
        if ($null -eq $st) { continue }
        $line = ('{0,-6} 파일 {1,6}개  {2,10}   {3}' -f $f.Label, $st.Count, (Format-Size $st.Bytes), $f.Path)
        if ($st.Count -gt 0) { Write-Host ('  ' + $line) -ForegroundColor Yellow } else { Write-Host ('  ' + $line) -ForegroundColor DarkGray }
    }
    Write-Host ''
    Write-Info '이 밖에도 함께 사라집니다: 브라우저 로그인·방문 기록·저장된 비밀번호, 메신저 대화와'
    Write-Info '받은 파일(기본 폴더), 카카오톡 대화와 받은 파일(기본 폴더), 프로그램 개인 설정.'
    Write-Warn '다음 담당 선생님께 넘길 업무 자료가 있다면 지우기 전에 먼저 전달해 주세요.'
    Show-Leftovers
}

# ───────────────────────── 2. 새 계정 만들기 ─────────────────────────
function Invoke-CreateAccount {
    Write-Head '2. 새 계정 만들기 (다음 선생님이 쓸 계정)'
    if (-not $script:IsAdmin) { Write-Bad '관리자 권한이 없어 계정을 만들 수 없습니다.'; return }

    Write-Info '이 PC에 남을 계정입니다. 개인 이름 대신 교실 이름을 권합니다. 예) 5-1, 과학실'
    $name = (Read-Host '  새 계정 이름 (그만두려면 그냥 엔터)').Trim()
    if (-not $name) { Write-Info '그만두었습니다.'; return }
    if ($name.Length -gt 20) { Write-Bad '이름은 20자 이하로 해 주세요.'; return }
    if ($name -match '["/\\\[\]:;|=,+*?<>@]') { Write-Bad '이름에 쓸 수 없는 기호가 들어 있습니다.'; return }
    if ($name.EndsWith('.')) { Write-Bad '이름은 마침표로 끝날 수 없습니다.'; return }
    if (Get-LocalUser -Name $name -ErrorAction SilentlyContinue) { Write-Bad '같은 이름의 계정이 이미 있습니다.'; return }

    Write-Host ''
    Write-Info '암호를 정합니다. 입력하는 글자는 화면에 보이지 않습니다.'
    Write-Info '암호는 학교에서 정한 임시 암호를 쓰고, 다음 선생님이 바꾸도록 안내해 주세요.'
    $pw1 = Read-Host '  새 계정 암호' -AsSecureString
    $pw2 = Read-Host '  암호 한 번 더' -AsSecureString
    $plain1 = (New-Object Net.NetworkCredential('', $pw1)).Password
    $plain2 = (New-Object Net.NetworkCredential('', $pw2)).Password
    if ($plain1 -cne $plain2) { Write-Bad '두 암호가 서로 다릅니다. 다시 시도해 주세요.'; return }
    $noPassword = ($plain1.Length -eq 0)
    $plain1 = $null; $plain2 = $null
    if ($noPassword) {
        Write-Warn '암호 없이 만들면 보안 점검(내PC지키미)에서 지적될 수 있습니다.'
        if (-not (Read-YesNo '그래도 암호 없이 만들까요?')) { Write-Info '그만두었습니다.'; return }
    }

    try {
        if ($noPassword) {
            New-LocalUser -Name $name -NoPassword -Description '교실 PC 정리 도우미로 만든 계정' | Out-Null
        } else {
            New-LocalUser -Name $name -Password $pw1 -PasswordNeverExpires -Description '교실 PC 정리 도우미로 만든 계정' | Out-Null
        }
    } catch {
        Write-Bad ('계정을 만들지 못했습니다: ' + $_.Exception.Message)
        Write-Info '암호 규칙(길이·복잡성) 때문일 수 있습니다. 더 긴 암호로 다시 시도해 주세요.'
        return
    }

    try {
        # S-1-5-32-544 = 관리자 그룹 (윈도우 언어와 상관없이 같음)
        Add-LocalGroupMember -SID 'S-1-5-32-544' -Member $name
    } catch {
        Write-Bad ('관리자 권한을 주지 못해 방금 만든 계정을 되돌립니다: ' + $_.Exception.Message)
        try { Remove-LocalUser -Name $name } catch { }
        return
    }

    Write-Ok ("'{0}' 계정을 관리자로 만들었습니다." -f $name)

    # 이 도우미가 지금 계정 폴더 안에 있으면 새 계정에서 못 쓰므로 공용 바탕 화면에 복사
    try {
        $here = $PSScriptRoot
        if ($here -and $here.StartsWith($env:USERPROFILE, [StringComparison]::OrdinalIgnoreCase)) {
            $dest = Join-Path (Join-Path $env:PUBLIC 'Desktop') '교실PC정리도우미'
            New-Item -ItemType Directory -Path $dest -Force | Out-Null
            Get-ChildItem -LiteralPath $here -File | Where-Object { $_.Extension -eq '.bat' -or $_.Extension -eq '.ps1' } | Copy-Item -Destination $dest -Force
            Write-Ok '새 계정에서도 쓸 수 있게 도우미를 공용 바탕 화면에 복사했습니다.'
            Write-Info '   새 계정 바탕 화면의 [교실PC정리도우미] 폴더에서 다시 실행하면 됩니다.'
        }
    } catch {
        Write-Warn '도우미를 공용 바탕 화면에 복사하지 못했습니다. USB에 담아 두고 새 계정에서 실행해 주세요.'
    }

    Write-Host ''
    Write-Host '  다음 순서' -ForegroundColor White
    Write-Info '  ① 필요한 자료를 모두 옮겼는지 마지막으로 확인'
    Write-Info '  ② 열려 있는 창을 모두 닫고 [로그아웃]  ※ [사용자 전환]은 안 됩니다'
    Write-Info ("  ③ 로그인 화면 왼쪽 아래에서 '{0}' 선택 → 로그인" -f $name)
    Write-Info '  ④ 이 도우미를 다시 실행 → 메뉴 3'
    Write-Host ''
    if (Read-YesNo '저장하지 않은 작업이 없다면, 지금 바로 로그아웃할까요?') {
        & shutdown.exe /l
        exit
    }
}

# ───────────────────────── 3. 예전 계정 지우기 ─────────────────────────
function Invoke-DeleteAccount {
    Write-Head '3. 예전 계정 지우기 (새 계정으로 로그인한 뒤에)'
    if (-not $script:IsAdmin) { Write-Bad '관리자 권한이 없어 계정을 지울 수 없습니다.'; return }
    if ($script:Mismatch) {
        Write-Bad '화면에 로그인한 계정과 이 도우미를 실행한 계정이 다릅니다.'
        Write-Info ('   화면에 로그인한 계정: ' + $script:ConsoleName)
        Write-Info ('   도우미를 실행한 계정: ' + $script:MyName)
        Write-Info '새 계정이 관리자가 아닐 때 생기는 일입니다. 잘못 지우는 일을 막기 위해 여기서 멈춥니다.'
        Write-Info '예전 계정으로 로그인해 새 계정을 관리자로 바꾼 뒤 다시 해 주세요.'
        return
    }

    $all = @(Get-UserProfiles)
    $targets = @($all | Where-Object {
        ($_.SID -ne $script:MySid) -and ($_.SID -ne $script:ConsoleSid) -and ($_.Rid -ge 1000)
    })
    if ($targets.Count -eq 0) {
        Write-Info '지울 수 있는 다른 계정이 없습니다.'
        Write-Info '지금 로그인한 계정은 지울 수 없습니다. 예전 계정에서 메뉴 2로 새 계정을 만들고,'
        Write-Info '새 계정으로 로그인한 다음 이 메뉴를 실행해 주세요.'
        return
    }

    Write-Info ('지금 계정(지워지지 않음): ' + $script:MyName)
    Write-Host ''
    for ($i = 0; $i -lt $targets.Count; $i++) {
        $t = $targets[$i]
        $label = $t.Name
        if (-not $label) { $label = '(계정은 이미 없고 자료 폴더만 남음)' }
        $state = ''
        if ($t.Loaded) { $state = '  ← 아직 로그인 중' }
        Write-Host ('  [{0}] {1}   {2}{3}' -f ($i + 1), $label, $t.Path, $state)
    }
    Write-Host ''
    $pick = (Read-Host '  지울 계정 번호 (그만두려면 그냥 엔터)').Trim()
    if (-not $pick) { Write-Info '그만두었습니다.'; return }
    $n = 0
    if (-not [int]::TryParse($pick, [ref]$n) -or $n -lt 1 -or $n -gt $targets.Count) { Write-Bad '번호를 다시 확인해 주세요.'; return }
    $t = $targets[$n - 1]

    if ($t.Loaded) {
        Write-Bad '이 계정은 아직 로그인(또는 사용자 전환) 상태라서 지울 수 없습니다.'
        Write-Info 'PC를 [다시 시작]한 뒤, 새 계정으로만 로그인해서 다시 실행해 주세요.'
        return
    }

    Write-Host ''
    Write-Info '자료 크기를 계산하고 있습니다…'
    $st = Get-FolderStat $t.Path -IncludeHidden
    Write-Host ''
    Write-Host '  지울 대상' -ForegroundColor White
    Write-Info ('   계정  : ' + $t.Name)
    Write-Info ('   폴더  : ' + $t.Path)
    if ($st) { Write-Info ('   분량  : 파일 {0:N0}개, {1}' -f $st.Count, (Format-Size $st.Bytes)) }
    foreach ($sub in @(@('Desktop', '바탕 화면'), @('Documents', '문서'), @('Downloads', '다운로드'))) {
        $sp = Join-Path $t.Path $sub[0]
        $ss = Get-FolderStat $sp
        if ($ss -and $ss.Count -gt 0) { Write-Warn ('{0}에 파일 {1}개가 남아 있습니다.' -f $sub[1], $ss.Count) }
    }
    Write-Host ''
    Write-Host '  이 계정의 바탕 화면·문서·다운로드, 브라우저 기록, 메신저 대화가 모두 사라지고' -ForegroundColor Red
    Write-Host '  되돌릴 수 없습니다.' -ForegroundColor Red
    Write-Host ''
    if (-not (Read-YesNo '필요한 자료를 모두 옮겼나요?')) { Write-Info '그만두었습니다. 자료를 옮긴 뒤 다시 실행해 주세요.'; return }

    $expect = $t.Short
    if (-not $expect) { $expect = Split-Path -Path $t.Path -Leaf }
    $typed = (Read-Host ("  확인을 위해 계정 이름 '{0}' 을(를) 그대로 입력해 주세요" -f $expect)).Trim()
    if ($typed -ne $expect) { Write-Bad '이름이 다릅니다. 지우지 않았습니다.'; return }

    # ① 자료 폴더(프로필) 지우기
    Write-Info '지우는 중입니다. 창을 닫지 말고 기다려 주세요…'
    try {
        Remove-CimInstance -InputObject $t.Raw
    } catch {
        Write-Bad ('자료 폴더를 지우지 못했습니다: ' + $_.Exception.Message)
        Write-Info 'PC를 [다시 시작]한 뒤 새 계정으로만 로그인해서 다시 시도해 주세요. 계정은 그대로 두었습니다.'
        return
    }
    if (Test-Path -LiteralPath $t.Path) {
        try { Remove-Item -LiteralPath $t.Path -Recurse -Force -ErrorAction Stop } catch { }
    }
    if (Test-Path -LiteralPath $t.Path) {
        Write-Warn ('폴더 일부가 남았습니다: ' + $t.Path)
        Write-Info '   PC를 다시 시작한 뒤 탐색기에서 이 폴더를 직접 지워 주세요.'
    } else {
        Write-Ok '자료 폴더를 지웠습니다.'
    }

    # ② 계정 지우기
    if ($t.Name) {
        try {
            Remove-LocalUser -SID $t.SID
            Write-Ok ("'{0}' 계정을 지웠습니다." -f $t.Short)
        } catch {
            Write-Warn ('계정 자체는 지우지 못했습니다: ' + $_.Exception.Message)
            Write-Info '   설정 > 계정 > 다른 사용자에서 직접 제거해 주세요.'
        }
    }

    Write-Host ''
    Write-Info '이어서 메뉴 4로 남은 흔적을 정리하고, 메뉴 5로 최종 점검을 해 주세요.'
}

# ───────────────────────── 4. 남은 흔적 정리 ─────────────────────────
function Invoke-Cleanup {
    Show-Leftovers
    if (-not $script:IsAdmin) { return }

    $bins = @(Get-OrphanRecycleBins)
    if ($bins.Count -gt 0) {
        Write-Host ''
        if (Read-YesNo ('지운 계정의 휴지통 {0}곳을 비울까요?' -f $bins.Count)) {
            foreach ($b in $bins) {
                try { Remove-Item -LiteralPath $b -Recurse -Force -ErrorAction Stop; Write-Ok ('비움: ' + $b) }
                catch { Write-Warn ('비우지 못함: ' + $b) }
            }
        }
    }

    $shadow = Get-ShadowCount
    if ($shadow -gt 0) {
        Write-Host ''
        Write-Warn ('복원 지점 {0}개가 있습니다. 지우면 윈도우를 과거 시점으로 되돌리는 기능은 새 복원 지점이 생길 때까지 쓸 수 없습니다.' -f $shadow)
        if (Read-YesNo '예전 계정을 이미 지웠고, 복원 지점을 모두 지워도 됩니까?') {
            & vssadmin.exe delete shadows /all /quiet | Out-Null
            $left = Get-ShadowCount
            if ($left -eq 0) { Write-Ok '복원 지점을 지웠습니다.' }
            else { Write-Warn '복원 지점을 다 지우지 못했습니다. 제어판 > 시스템 > 시스템 보호 > 구성 > 삭제로 직접 지워 주세요.' }
        }
    }

    $certs = @(Get-CertFolders)
    foreach ($c in $certs) {
        Write-Host ''
        Write-Warn ('인증서 폴더: ' + $c)
        Write-Info '   지우면 이 PC에 저장된 인증서로는 더 로그인할 수 없습니다.'
        if (Read-YesNo '인증서를 다른 곳으로 옮겼고, 이 폴더를 지워도 됩니까?') {
            $leaf = Split-Path -Path $c -Leaf
            $typed = (Read-Host ("  확인을 위해 '{0}' 을(를) 입력해 주세요" -f $leaf)).Trim()
            if ($typed -ne $leaf) { Write-Info '입력이 달라 지우지 않았습니다.'; continue }
            try { Remove-Item -LiteralPath $c -Recurse -Force -ErrorAction Stop; Write-Ok ('지움: ' + $c) }
            catch { Write-Warn ('지우지 못했습니다: ' + $_.Exception.Message) }
        }
    }

    Write-Host ''
    Write-Info '이 방법은 일반 삭제입니다. PC를 폐기하거나 학교 밖으로 내보낼 때는'
    Write-Info '저장장치 완전삭제를 따로 해야 하니 정보 담당 선생님께 알려 주세요.'
    $toolCopy = Join-Path (Join-Path $env:PUBLIC 'Desktop') '교실PC정리도우미'
    if (Test-Path -LiteralPath $toolCopy) {
        Write-Info '다 끝났으면 바탕 화면의 [교실PC정리도우미] 폴더도 지워 주세요.'
    }
}

# ───────────────────────── 5. 최종 점검 ─────────────────────────
function Invoke-FinalCheck {
    Write-Head '5. 최종 점검 - 정말 다 정리됐는지 한 번 더 확인'
    Write-Info '지우지는 않고 확인만 합니다. 드라이브가 크면 몇 분 걸릴 수 있습니다.'
    Write-Host ''
    $script:Problems = 0
    function Pass($text) { Write-Host ('  [통과] ' + $text) -ForegroundColor Green }
    function Fail($text) { $script:Problems++; Write-Host ('  [확인 필요] ' + $text) -ForegroundColor Yellow }

    # ① 다른 계정
    $all = @(Get-UserProfiles)
    $others = @($all | Where-Object { ($_.SID -ne $script:MySid) -and ($_.SID -ne $script:ConsoleSid) -and ($_.Rid -ge 1000) })
    if ($others.Count -eq 0) { Pass '지금 계정 말고 다른 사용자 계정이 없습니다.' }
    else {
        Fail ('다른 사용자 계정이 {0}개 남아 있습니다.' -f $others.Count)
        foreach ($o in $others) { Write-Info ('       ' + $o.Name + '   ' + $o.Path) }
    }

    # ② C:\Users 아래 주인 없는 폴더
    $usersRoot = Join-Path $env:SystemDrive 'Users'
    $known = @($all | ForEach-Object { $_.Path }) + @($env:USERPROFILE, $env:PUBLIC)
    $skip = @('Public', 'Default', 'Default User', 'All Users', 'defaultuser0', 'Administrator')
    $orphans = @(Get-ChildItem -LiteralPath $usersRoot -Directory -ErrorAction SilentlyContinue | Where-Object { ($skip -notcontains $_.Name) -and ($known -notcontains $_.FullName) })
    if ($orphans.Count -eq 0) { Pass '사용자 폴더(C:\Users)에 남은 예전 폴더가 없습니다.' }
    else {
        Fail ('사용자 폴더에 주인 없는 폴더가 {0}개 있습니다. 탐색기에서 직접 지워 주세요.' -f $orphans.Count)
        foreach ($o in $orphans) { Write-Info ('       ' + $o.FullName) }
    }

    # ③ 인증서
    $certs = @(Get-CertFolders)
    if ($certs.Count -eq 0) { Pass '인증서 폴더가 없습니다.' }
    else { Fail ('인증서 폴더가 남아 있습니다: ' + ($certs -join ', ')) }

    # ④ 지운 계정의 휴지통
    $bins = @(Get-OrphanRecycleBins)
    if ($bins.Count -eq 0) { Pass '지운 계정의 휴지통이 없습니다.' }
    else { Fail ('지운 계정의 휴지통이 {0}곳 남아 있습니다. (메뉴 4)' -f $bins.Count) }

    # ⑤ 복원 지점
    $shadow = Get-ShadowCount
    if ($shadow -eq 0) { Pass '복원 지점이 없습니다.' }
    elseif ($shadow -gt 0) { Fail ('복원 지점이 {0}개 남아 있습니다. (메뉴 4)' -f $shadow) }
    else { Fail '복원 지점을 확인하지 못했습니다. 제어판 > 시스템 > 시스템 보호에서 직접 확인해 주세요.' }

    # ⑥ 계정 밖에 남은 문서·사진 파일
    Write-Host ''
    Write-Info '계정 폴더 밖에 남은 문서·사진 파일을 찾고 있습니다…'
    $exts = @('.hwp', '.hwpx', '.xls', '.xlsx', '.xlsm', '.csv', '.doc', '.docx', '.ppt', '.pptx', '.pdf', '.txt',
              '.jpg', '.jpeg', '.png', '.heic', '.mp4', '.mov', '.zip', '.egg', '.alz', '.pfx', '.p12')
    $places = @()
    foreach ($r in (Get-RootExtras)) { $places += $r.FullName }
    foreach ($sub in @('Desktop', 'Documents', 'Downloads', 'Pictures', 'Videos')) {
        $pp = Join-Path $env:PUBLIC $sub
        if (Test-Path -LiteralPath $pp) { $places += $pp }
    }
    foreach ($d in (Get-OtherDrives)) { $places += ($d.DeviceID + '\') }
    $toolCopy = Join-Path (Join-Path $env:PUBLIC 'Desktop') '교실PC정리도우미'
    $found = @()
    foreach ($pl in $places) {
        if (Test-Path -LiteralPath $pl -PathType Leaf) {
            $item = Get-Item -LiteralPath $pl -ErrorAction SilentlyContinue
            if ($item -and ($exts -contains $item.Extension.ToLower())) { $found += $item }
            continue
        }
        $found += @(Get-ChildItem -LiteralPath $pl -Recurse -File -ErrorAction SilentlyContinue | Where-Object {
            ($exts -contains $_.Extension.ToLower()) -and (-not $_.FullName.StartsWith($toolCopy, [StringComparison]::OrdinalIgnoreCase))
        })
    }
    if ($found.Count -eq 0) { Pass '계정 폴더 밖에서 문서·사진 파일을 찾지 못했습니다.' }
    else {
        Fail ('계정 폴더 밖에 문서·사진 파일이 {0}개 있습니다. 내 자료인지 확인해 주세요.' -f $found.Count)
        $found | Select-Object -First 20 | ForEach-Object { Write-Info ('       ' + $_.FullName) }
        if ($found.Count -gt 20) { Write-Info ('       … 외 {0}개' -f ($found.Count - 20)) }
        Write-Info '       학교 공용 자료나 프로그램 파일일 수도 있습니다. 내 것만 지우면 됩니다.'
    }

    Write-Host ''
    Write-Rule
    if ($script:Problems -eq 0) {
        Write-Host '  모두 통과했습니다. 이 PC는 넘겨도 됩니다.' -ForegroundColor Green
    } else {
        Write-Host ('  확인이 필요한 항목이 {0}건 있습니다. 정리한 뒤 이 점검을 다시 돌려 주세요.' -f $script:Problems) -ForegroundColor Yellow
    }
    Write-Info '이 점검이 못 보는 것: 브라우저·메신저·카카오톡에 로그인 정보가 남았는지는'
    Write-Info '직접 한 번씩 열어서 확인해 주세요.'
}

# ───────────────────────── 자료 고르기 (폴더 정리) ─────────────────────────
# file-organize.ps1 을 따로 띄운다. 파일을 지우지 않고, 고른 폴더 안에서 옮기기만 한다.
function Invoke-Organize($mode) {
    if ($mode -eq 'undo') { Write-Head '자료 고르기 되돌리기' } else { Write-Head '자료 고르기 - 폴더를 골라 용도별로 나누기' }
    $ps1 = Join-Path $PSScriptRoot 'file-organize.ps1'
    if (-not (Test-Path -LiteralPath $ps1)) {
        Write-Bad 'file-organize.ps1 파일을 찾지 못했습니다. 압축을 푼 폴더에 함께 두고 다시 실행해 주세요.'
        return
    }
    if ($mode -ne 'undo') {
        Write-Info '폴더를 고르면 그 안의 파일을 이름을 보고 용도별 폴더로 나눕니다.'
        Write-Info '폴더는 여러 개 고를 수 있고, D: 같은 자료 드라이브는 통째로 고를 수 있습니다. (C: 통째로는 안 됩니다)'
        Write-Info '나누는 기준은 학교용(담임 · 비담임 · 비교과) · 개인용 · 내 규칙(분류규칙.txt) 가운데 고릅니다.'
        Write-Info '캡처·임시 파일, 내용이 똑같은 파일은 [삭제대기] 폴더에 모읍니다.'
        Write-Info '지우는 것은 없고, 옮기기 전에 계획을 먼저 보여 줍니다. 메뉴 7 로 되돌릴 수 있습니다.'
        if ($script:Mismatch) { Write-Warn ('폴더 고르는 창은 실행 계정 기준으로 열립니다. C:\Users\' + $script:ConsoleName + ' 아래에서 내 폴더를 찾아 주세요.') }
        Write-Host ''
        Write-Info '폴더 고르는 창이 다른 창 뒤에 숨어 있을 수 있습니다. 작업 표시줄을 확인해 주세요.'
    }
    $exe = Join-Path $PSHOME 'powershell.exe'
    & $exe -NoProfile -STA -ExecutionPolicy Bypass -File $ps1 -Mode $mode
}

# ───────────────────────── 메뉴 ─────────────────────────
function Show-Menu {
    Clear-Host
    Write-Host ''
    Write-Host '  교실 PC 정리 도우미' -ForegroundColor Cyan
    Write-Host '  교실을 옮기기 전, 내 계정과 자료를 통째로 정리합니다.' -ForegroundColor DarkGray
    Write-Rule
    $os = ''
    try { $os = (Get-CimInstance -ClassName Win32_OperatingSystem).Caption } catch { }
    Write-Info ('PC 이름   : ' + $env:COMPUTERNAME + '   ' + $os)
    Write-Info ('지금 계정 : ' + $script:MyName)
    if ($script:IsAdmin) { Write-Info '권한      : 관리자' } else { Write-Host '  권한      : 관리자 아님 - 점검만 할 수 있습니다' -ForegroundColor Yellow }
    if ($script:Mismatch) { Write-Host ('  화면에 로그인한 계정은 ' + $script:ConsoleName + ' 입니다 (실행 계정과 다름)') -ForegroundColor Yellow }
    Write-Rule
    Write-Host '  예전(내) 계정에서' -ForegroundColor White
    Write-Info '  1. 떠나기 전 점검 - 사라질 자료와 남는 자료 보기'
    Write-Info '  2. 새 계정 만들기 - 다음 선생님이 쓸 계정'
    Write-Info '  6. 자료 고르기 - 폴더를 골라 용도별로 나누고 삭제대기 모으기 (지우지 않음)'
    Write-Info '  7. 자료 고르기 되돌리기 - 6 으로 옮긴 파일을 원래 자리로'
    Write-Host '  새 계정으로 로그인한 뒤' -ForegroundColor White
    Write-Info '  3. 예전 계정 지우기 - 계정과 자료를 통째로 삭제'
    Write-Info '  4. 남은 흔적 정리 - 인증서, 다른 드라이브, 휴지통, 복원 지점'
    Write-Info '  5. 최종 점검 - 다 정리됐는지 한 번 더 확인 (지우지 않음)'
    Write-Host ''
    Write-Info '  0. 끝내기'
    Write-Rule
}

while ($true) {
    Show-Menu
    $choice = (Read-Host '  번호를 입력하세요').Trim()
    try {
        switch ($choice) {
            '1' { Invoke-Check; Wait-Enter }
            '2' { Invoke-CreateAccount; Wait-Enter }
            '3' { Invoke-DeleteAccount; Wait-Enter }
            '4' { Invoke-Cleanup; Wait-Enter }
            '5' { Invoke-FinalCheck; Wait-Enter }
            '6' { Invoke-Organize 'run'; Wait-Enter }
            '7' { Invoke-Organize 'undo'; Wait-Enter }
            '0' { exit }
            default { }
        }
    } catch {
        Write-Host ''
        Write-Bad ('예상하지 못한 오류로 이 작업을 멈췄습니다: ' + $_.Exception.Message)
        Wait-Enter
    }
}
