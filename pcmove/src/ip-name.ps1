#requires -version 5.1
# IP · 컴퓨터 이름 맞추기
# 새 학기에 정보 담당이 지정해 준 IP 주소와 컴퓨터 이름으로 바꿉니다.
# 지금 설정을 먼저 보여 주고, 바꿀 내용을 확인받은 뒤에만 바꿉니다.
# 같은 폴더에 [지정목록.csv] 가 있으면 목록에서 내 교실을 골라 넣을 수 있습니다.

$ErrorActionPreference = 'Stop'
try { $Host.UI.RawUI.WindowTitle = 'IP · 컴퓨터 이름 맞추기' } catch { }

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

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# ───────────────────────── 주소 계산 ─────────────────────────
# 올바른 IPv4 주소면 '10.1.2.3' 꼴로 다듬어 돌려주고, 아니면 빈 문자열
function Format-IPv4($text) {
    $t = ([string]$text).Trim()
    if ($t -notmatch '^\d{1,3}(\.\d{1,3}){3}$') { return '' }
    $parts = @()
    foreach ($p in $t.Split('.')) {
        $n = [int]$p
        if ($n -gt 255) { return '' }
        $parts += $n
    }
    return ($parts -join '.')
}

function Get-Bits($ip) {
    $s = ''
    foreach ($p in $ip.Split('.')) { $s += [Convert]::ToString([int]$p, 2).PadLeft(8, '0') }
    return $s
}

# '255.255.255.0' → 24, 올바른 서브넷 마스크가 아니면 -1
function ConvertTo-Prefix($mask) {
    $m = Format-IPv4 $mask
    if (-not $m) { return -1 }
    $bits = Get-Bits $m
    if ($bits -notmatch '^1+0*$') { return -1 }
    return ($bits -replace '0', '').Length
}

# 24 → '255.255.255.0'
function ConvertTo-Mask([int]$prefix) {
    $bits = ('1' * $prefix).PadRight(32, '0')
    $parts = @()
    foreach ($i in 0..3) { $parts += [Convert]::ToInt32($bits.Substring($i * 8, 8), 2) }
    return ($parts -join '.')
}

# IP · 서브넷 마스크 · 게이트웨이가 서로 맞는지 확인. 문제가 없으면 빈 문자열, 있으면 이유
function Test-Plan($ip, $mask, $gateway) {
    $prefix = ConvertTo-Prefix $mask
    if ($prefix -lt 1) { return '서브넷 마스크가 올바르지 않습니다. 예) 255.255.255.0' }
    if ($ip -eq $gateway) { return 'IP 주소와 게이트웨이가 같습니다. 받은 값을 다시 확인해 주세요.' }
    $ipBits = Get-Bits $ip
    $gwBits = Get-Bits $gateway
    if ($ipBits.Substring(0, $prefix) -ne $gwBits.Substring(0, $prefix)) {
        return ('IP 주소(' + $ip + ')와 게이트웨이(' + $gateway + ')가 같은 대역이 아닙니다. 숫자를 잘못 넣지 않았는지 확인해 주세요.')
    }
    if ($prefix -le 30) {
        $hostBits = $ipBits.Substring($prefix)
        if ($hostBits -notmatch '1' -or $hostBits -notmatch '0') { return ('IP 주소 ' + $ip + ' 는 PC에 쓸 수 없는 주소입니다(대역의 첫 주소 또는 끝 주소).') }
    }
    return ''
}

# 컴퓨터 이름 규칙 확인. 문제가 없으면 빈 문자열, 있으면 이유
function Test-ComputerName($name) {
    if ($name -notmatch '^[A-Za-z0-9가-힣-]+$') { return '컴퓨터 이름에는 한글, 영문, 숫자, 붙임표(-)만 쓸 수 있습니다. 띄어쓰기와 밑줄(_)은 안 됩니다.' }
    if ($name.StartsWith('-') -or $name.EndsWith('-')) { return '컴퓨터 이름은 붙임표(-)로 시작하거나 끝날 수 없습니다.' }
    if ($name -match '^\d+$') { return '컴퓨터 이름을 숫자만으로 지을 수는 없습니다.' }
    $len = 0
    foreach ($c in $name.ToCharArray()) { if ([int]$c -gt 127) { $len += 2 } else { $len += 1 } }
    if ($len -gt 15) { return '컴퓨터 이름이 너무 깁니다. 영문 · 숫자는 15자, 한글은 7자까지입니다(한글 한 글자는 두 자로 셉니다).' }
    return ''
}

# ───────────────────────── 지금 상태 파악 ─────────────────────────
# 랜선으로 연결된 어댑터를 앞에 오게 정렬
function Get-Adapters {
    $all = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue)
    return @($all | Sort-Object @{ Expression = { $_.Status -ne 'Up' } }, @{ Expression = { $_.PhysicalMediaType -ne '802.3' } }, Name)
}

function Get-Current($adapter) {
    $idx = $adapter.ifIndex
    $addr = Get-NetIPAddress -InterfaceIndex $idx -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
    $route = Get-NetRoute -InterfaceIndex $idx -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Select-Object -First 1
    $dnsInfo = Get-DnsClientServerAddress -InterfaceIndex $idx -AddressFamily IPv4 -ErrorAction SilentlyContinue
    $ipIf = Get-NetIPInterface -InterfaceIndex $idx -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1

    $ip = ''; $mask = ''; $gateway = ''; $dns = @()
    # 169.254.x.x 는 주소를 받지 못했을 때 윈도우가 임시로 붙인 주소라서 없는 것으로 봄
    if ($addr -and $addr.IPAddress -and ($addr.IPAddress -notlike '169.254.*')) {
        $ip = [string]$addr.IPAddress
        $mask = ConvertTo-Mask ([int]$addr.PrefixLength)
    }
    if ($route -and $route.NextHop -and $route.NextHop -ne '0.0.0.0') { $gateway = [string]$route.NextHop }
    if ($dnsInfo) { $dns = @($dnsInfo.ServerAddresses | Where-Object { $_ }) }

    return [pscustomobject]@{
        Alias   = [string]$adapter.Name
        Mac     = [string]$adapter.MacAddress
        Up      = ($adapter.Status -eq 'Up')
        Dhcp    = [bool]($ipIf -and ([string]$ipIf.Dhcp -eq 'Enabled'))
        IP      = $ip
        Mask    = $mask
        Gateway = $gateway
        Dns1    = [string]($dns | Select-Object -First 1)
        Dns2    = [string]($dns | Select-Object -Skip 1 -First 1)
    }
}

function Show-Current($cur, $pcName) {
    Write-Info ('컴퓨터 이름    : ' + $pcName)
    Write-Info ('네트워크 연결  : ' + $cur.Alias + '  (MAC ' + $cur.Mac + ')')
    if ($cur.IP) {
        $how = '수동으로 넣은 주소'
        if ($cur.Dhcp) { $how = '자동으로 받은 주소' }
        Write-Info ('IP 주소        : ' + $cur.IP + '  (' + $how + ')')
        Write-Info ('서브넷 마스크  : ' + $cur.Mask)
    } else {
        Write-Info 'IP 주소        : 없음'
    }
    $gw = $cur.Gateway; if (-not $gw) { $gw = '없음' }
    $dns = (@($cur.Dns1, $cur.Dns2) | Where-Object { $_ }) -join ', '; if (-not $dns) { $dns = '없음' }
    Write-Info ('게이트웨이     : ' + $gw)
    Write-Info ('DNS 서버       : ' + $dns)
}

# ───────────────────────── 지정목록.csv ─────────────────────────
# 머리글 이름으로 읽음: 교실, 컴퓨터명, IP (선택: 서브넷마스크, 게이트웨이, DNS1, DNS2)
function Read-List($folder) {
    $file = Join-Path $folder '지정목록.csv'
    if (-not (Test-Path -LiteralPath $file)) { return @() }
    $rows = @()
    try { $rows = @(Get-Content -LiteralPath $file | Where-Object { $_.Trim() } | ConvertFrom-Csv) } catch { $rows = @() }
    $list = @()
    foreach ($r in $rows) {
        $get = {
            param($key)
            $prop = $r.PSObject.Properties | Where-Object { $_.Name.Trim() -eq $key } | Select-Object -First 1
            if ($prop -and $prop.Value) { return ([string]$prop.Value).Trim() }
            return ''
        }
        $item = [pscustomobject]@{
            Room = (& $get '교실'); Name = (& $get '컴퓨터명'); IP = (Format-IPv4 (& $get 'IP'))
            Mask = (Format-IPv4 (& $get '서브넷마스크')); Gateway = (Format-IPv4 (& $get '게이트웨이'))
            Dns1 = (Format-IPv4 (& $get 'DNS1')); Dns2 = (Format-IPv4 (& $get 'DNS2'))
        }
        if ($item.Name -or $item.IP) { $list += $item }
    }
    if ($rows.Count -gt 0 -and $list.Count -eq 0) {
        Write-Warn '[지정목록.csv] 를 찾았지만 읽을 수 있는 줄이 없습니다. 첫 줄 머리글이 교실,컴퓨터명,IP 인지 확인해 주세요.'
    }
    return $list
}

function Select-FromList($list) {
    Write-Head '지정 목록에서 내 교실 고르기'
    $i = 0
    foreach ($x in $list) {
        $i++
        Write-Info (('{0,3}' -f $i) + ')  ' + $x.Room.PadRight(10) + '  ' + $x.Name.PadRight(16) + '  ' + $x.IP)
    }
    Write-Info '  0)  목록에 없음 — 직접 입력'
    while ($true) {
        $a = (Read-Host '  번호를 넣어 주세요').Trim()
        if ($a -match '^\d+$' -and [int]$a -ge 0 -and [int]$a -le $list.Count) {
            if ([int]$a -eq 0) { return $null }
            return $list[[int]$a - 1]
        }
        Write-Info ('0 부터 ' + $list.Count + ' 까지의 번호를 넣어 주세요.')
    }
}

# ───────────────────────── 입력 받기 ─────────────────────────
# $default 가 있으면 엔터로 그 값을 씀. $optional 이면 비워 둘 수 있음
function Read-IPv4($label, $default, [switch]$Optional) {
    while ($true) {
        $hint = ''
        if ($default) { $hint = ' [엔터 = ' + $default + ']' }
        elseif ($Optional) { $hint = ' [없으면 엔터]' }
        $a = (Read-Host ('  ' + $label + $hint)).Trim()
        if (-not $a) {
            if ($default) { return $default }
            if ($Optional) { return '' }
            Write-Info '값을 넣어 주세요.'
            continue
        }
        $ip = Format-IPv4 $a
        if ($ip) { return $ip }
        Write-Info '숫자 네 묶음을 점으로 이어 넣어 주세요. 예) 10.1.2.34'
    }
}

function Read-Name($current) {
    while ($true) {
        $a = (Read-Host ('  새 컴퓨터 이름 [그대로 두려면 엔터 = ' + $current + ']')).Trim()
        if (-not $a) { return '' }
        $why = Test-ComputerName $a
        if (-not $why) { return $a }
        Write-Info $why
    }
}

# ───────────────────────── 바꾸기 ─────────────────────────
function Invoke-Netsh($arguments) {
    # 윈도우 파워셸 5.1 은 오류 출력을 받으면 바로 멈추므로 여기서만 잠시 풀어 둠
    $ErrorActionPreference = 'Continue'
    $out = & netsh @arguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ('netsh ' + ($arguments -join ' ') + "`r`n" + (($out | Out-String).Trim()))
    }
}

function Set-Network($alias, $plan) {
    $name = 'name=' + $alias
    Invoke-Netsh @('interface', 'ipv4', 'set', 'address', $name, 'static', $plan.IP, $plan.Mask, $plan.Gateway)
    Invoke-Netsh @('interface', 'ipv4', 'set', 'dnsservers', $name, 'static', $plan.Dns1, 'primary', 'validate=no')
    if ($plan.Dns2) {
        Invoke-Netsh @('interface', 'ipv4', 'add', 'dnsservers', $name, $plan.Dns2, 'index=2', 'validate=no')
    }
}

function Save-Result($folder, $lines) {
    try {
        $file = Join-Path $folder ('변경결과_' + (Get-Date -Format 'yyyyMMdd_HHmm') + '.txt')
        Set-Content -LiteralPath $file -Value $lines -Encoding UTF8
        return $file
    } catch { return '' }
}

# ───────────────────────── 전체 흐름 ─────────────────────────
function Invoke-Main($folder) {
    Write-Head 'IP · 컴퓨터 이름 맞추기'
    Write-Info '정보 담당에게 받은 IP 주소와 컴퓨터 이름으로 이 PC의 설정을 바꿉니다.'
    Write-Info '바꾸기 전에 내용을 한 번 더 보여 드립니다.'

    if (-not (Test-Admin)) {
        Write-Bad '관리자 권한으로 실행되지 않았습니다.'
        Write-Info '[IP컴퓨터명변경.bat] 을 두 번 눌러 실행하고, 확인 창에서 [예]를 눌러 주세요.'
        return
    }

    # 1) 어댑터 고르기
    $adapters = @(Get-Adapters)
    if ($adapters.Count -eq 0) {
        Write-Bad '네트워크 어댑터를 찾지 못했습니다. 정보 담당에게 알려 주세요.'
        return
    }
    $adapter = $adapters[0]
    $wiredUp = @($adapters | Where-Object { $_.Status -eq 'Up' -and $_.PhysicalMediaType -eq '802.3' })
    if ($wiredUp.Count -ne 1) {
        Write-Head '어느 연결을 바꿀까요'
        $i = 0
        foreach ($a in $adapters) {
            $i++
            $state = '연결 안 됨'
            if ($a.Status -eq 'Up') { $state = '연결됨' }
            Write-Info (('{0,3}' -f $i) + ')  ' + $a.Name + '  —  ' + $a.InterfaceDescription + '  (' + $state + ')')
        }
        Write-Info '교실 PC는 보통 랜선을 꽂은 [이더넷]입니다.'
        while ($true) {
            $pick = (Read-Host '  번호를 넣어 주세요').Trim()
            if ($pick -match '^\d+$' -and [int]$pick -ge 1 -and [int]$pick -le $adapters.Count) { break }
            Write-Info ('1 부터 ' + $adapters.Count + ' 까지의 번호를 넣어 주세요.')
        }
        $adapter = $adapters[[int]$pick - 1]
    }

    # 2) 지금 설정
    $pcName = $env:COMPUTERNAME
    $cur = Get-Current $adapter
    Write-Head '지금 설정'
    Show-Current $cur $pcName
    if (-not $cur.Up) { Write-Warn '이 연결은 지금 끊겨 있습니다. 랜선이 꽂혀 있는지 확인해 주세요. 설정은 바꿀 수 있습니다.' }

    # 3) 새 값 받기
    $picked = $null
    $list = @(Read-List $folder)
    if ($list.Count -gt 0) { $picked = Select-FromList $list }

    $newName = ''; $newIp = ''
    if ($picked) {
        if ($picked.Name) {
            $why = Test-ComputerName $picked.Name
            if ($why) { Write-Warn ('목록의 컴퓨터 이름 [' + $picked.Name + '] 을 쓸 수 없습니다. ' + $why); Write-Info '컴퓨터 이름은 바꾸지 않습니다. 정보 담당에게 알려 주세요.' }
            else { $newName = $picked.Name }
        }
        $newIp = $picked.IP
    } else {
        Write-Head '새 값 넣기'
        Write-Info '받은 값을 그대로 넣어 주세요. 바꾸지 않을 항목은 엔터만 누릅니다.'
        $newName = Read-Name $pcName
        while ($true) {
            $a = (Read-Host '  새 IP 주소 [그대로 두려면 엔터]').Trim()
            if (-not $a) { break }
            $newIp = Format-IPv4 $a
            if ($newIp) { break }
            Write-Info '숫자 네 묶음을 점으로 이어 넣어 주세요. 예) 10.1.2.34'
        }
    }
    if ($newName -and ($newName -ieq $pcName)) { $newName = '' }

    # 4) 서브넷 마스크 · 게이트웨이 · DNS
    $plan = $null
    if ($newIp) {
        $mask = $cur.Mask; $gateway = $cur.Gateway; $dns1 = $cur.Dns1; $dns2 = $cur.Dns2
        if ($picked) {
            if ($picked.Mask) { $mask = $picked.Mask }
            if ($picked.Gateway) { $gateway = $picked.Gateway }
            if ($picked.Dns1) { $dns1 = $picked.Dns1; $dns2 = $picked.Dns2 }
        }
        $ask = (-not $mask) -or (-not $gateway) -or (-not $dns1)
        while ($true) {
            if ($ask) {
                Write-Head '나머지 네트워크 값'
                Write-Info '정보 담당에게 받은 값을 넣어 주세요. 대괄호 안의 값이 맞으면 엔터만 누릅니다.'
                $newIp = Read-IPv4 'IP 주소' $newIp
                $mask = Read-IPv4 '서브넷 마스크' $mask
                $gateway = Read-IPv4 '게이트웨이' $gateway
                $dns1 = Read-IPv4 '기본 DNS 서버' $dns1
                $dns2 = Read-IPv4 '보조 DNS 서버' $dns2 -Optional
            }
            $why = Test-Plan $newIp $mask $gateway
            if (-not $why) { break }
            Write-Warn $why
            $ask = $true
        }
        $plan = [pscustomobject]@{ IP = $newIp; Mask = $mask; Gateway = $gateway; Dns1 = $dns1; Dns2 = $dns2 }
        $same = ($plan.IP -eq $cur.IP) -and ($plan.Mask -eq $cur.Mask) -and ($plan.Gateway -eq $cur.Gateway) -and ($plan.Dns1 -eq $cur.Dns1) -and ($plan.Dns2 -eq $cur.Dns2) -and (-not $cur.Dhcp)
        if ($same) { $plan = $null }
    }

    if (-not $plan -and -not $newName) {
        Write-Head '바꿀 것이 없습니다'
        Write-Ok '지금 설정이 지정된 값과 같습니다.'
        return
    }

    # 5) 확인
    Write-Head '이렇게 바꿉니다'
    if ($newName) { Write-Info ('컴퓨터 이름    : ' + $pcName + '  →  ' + $newName) }
    else { Write-Info ('컴퓨터 이름    : ' + $pcName + '  (그대로)') }
    if ($plan) {
        $old = $cur.IP; if (-not $old) { $old = '없음' }
        Write-Info ('IP 주소        : ' + $old + '  →  ' + $plan.IP)
        Write-Info ('서브넷 마스크  : ' + $plan.Mask)
        Write-Info ('게이트웨이     : ' + $plan.Gateway)
        Write-Info ('DNS 서버       : ' + ((@($plan.Dns1, $plan.Dns2) | Where-Object { $_ }) -join ', '))
    } else {
        Write-Info 'IP 주소        : (그대로)'
    }
    Write-Host ''
    if (-not (Read-YesNo '받은 값과 같은지 확인하셨나요? 이대로 바꿀까요?')) {
        Write-Info '아무것도 바꾸지 않았습니다.'
        return
    }

    # 6) 같은 IP를 쓰는 기기가 이미 있는지
    if ($plan -and $plan.IP -ne $cur.IP -and $cur.Up) {
        $busy = $false
        try { $busy = [bool](Test-Connection -ComputerName $plan.IP -Count 1 -Quiet -ErrorAction SilentlyContinue) } catch { }
        if ($busy) {
            Write-Warn ($plan.IP + ' 주소를 이미 쓰고 있는 기기가 있습니다. 숫자를 잘못 넣었거나 예전 기기가 아직 그 주소를 쓰고 있을 수 있습니다.')
            if (-not (Read-YesNo '그래도 이 주소로 바꿀까요? 잘 모르겠으면 n 을 누르고 정보 담당에게 물어봐 주세요.')) {
                Write-Info '아무것도 바꾸지 않았습니다.'
                return
            }
        }
    }

    $log = @(
        ('IP · 컴퓨터 이름 변경 결과  ' + (Get-Date -Format 'yyyy-MM-dd HH:mm')),
        ('네트워크 연결 : ' + $cur.Alias + '  (MAC ' + $cur.Mac + ')'),
        ('바꾸기 전 : 이름 ' + $pcName + ' / IP ' + $cur.IP + ' / 서브넷 ' + $cur.Mask + ' / 게이트웨이 ' + $cur.Gateway + ' / DNS ' + $cur.Dns1 + ' ' + $cur.Dns2 + ' / 자동(DHCP) ' + $cur.Dhcp)
    )

    # 7) IP 바꾸기
    Write-Head '바꾸는 중'
    $ipDone = $false
    if ($plan) {
        try {
            Set-Network $cur.Alias $plan
            $ipDone = $true
            Write-Ok ('IP 주소를 바꿨습니다: ' + $plan.IP)
        } catch {
            Write-Bad 'IP 주소를 바꾸지 못했습니다.'
            Write-Info $_.Exception.Message
        }
        if ($ipDone -and $cur.Up) {
            Start-Sleep -Seconds 4
            $now = Get-NetIPAddress -InterfaceAlias $cur.Alias -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -eq $plan.IP } | Select-Object -First 1
            if ($now -and ([string]$now.AddressState -eq 'Duplicate')) {
                Write-Warn '같은 IP 주소를 쓰는 기기가 이미 있어서 이 PC는 인터넷이 되지 않습니다.'
                Write-Info '받은 IP 주소를 다시 확인하고, 맞게 넣었다면 정보 담당에게 알려 주세요.'
                $log += '결과 : IP 주소 충돌 — 같은 주소를 쓰는 기기가 있음'
            } else {
                $reach = $false
                try { $reach = [bool](Test-Connection -ComputerName $plan.Gateway -Count 2 -Quiet -ErrorAction SilentlyContinue) } catch { }
                if ($reach) { Write-Ok '게이트웨이와 연결되는 것을 확인했습니다.' }
                else { Write-Warn '게이트웨이에서 응답이 없습니다. 인터넷이 열리는지 직접 확인해 보고, 안 되면 정보 담당에게 알려 주세요.' }
            }
        }
    }

    # 8) 컴퓨터 이름 바꾸기
    $nameDone = $false
    if ($newName) {
        try {
            Rename-Computer -NewName $newName -Force -WarningAction SilentlyContinue | Out-Null
            $nameDone = $true
            Write-Ok ('컴퓨터 이름을 바꿨습니다: ' + $newName + '  (PC를 다시 시작하면 적용됩니다)')
        } catch {
            Write-Bad '컴퓨터 이름을 바꾸지 못했습니다.'
            Write-Info $_.Exception.Message
        }
    }

    # 9) 결과
    $finalName = $pcName; if ($nameDone) { $finalName = $newName }
    $finalIp = $cur.IP; if ($ipDone) { $finalIp = $plan.IP }
    if ($ipDone) { $log += ('바꾼 뒤   : IP ' + $plan.IP + ' / 서브넷 ' + $plan.Mask + ' / 게이트웨이 ' + $plan.Gateway + ' / DNS ' + $plan.Dns1 + ' ' + $plan.Dns2) }
    elseif ($plan) { $log += '바꾼 뒤   : IP 변경 실패' }
    if ($nameDone) { $log += ('바꾼 뒤   : 컴퓨터 이름 ' + $newName + ' (다시 시작 후 적용)') }
    elseif ($newName) { $log += '바꾼 뒤   : 컴퓨터 이름 변경 실패' }

    Write-Head '정보 담당에게 알려 줄 내용'
    Write-Info ('컴퓨터 이름 : ' + $finalName)
    Write-Info ('IP 주소     : ' + $finalIp)
    Write-Info ('MAC 주소    : ' + $cur.Mac)
    $saved = Save-Result $folder $log
    if ($saved) { Write-Info ('같은 내용을 파일로 남겼습니다: ' + $saved) }

    if ($nameDone) {
        Write-Host ''
        if (Read-YesNo '열어 둔 문서를 모두 저장하셨나요? 지금 PC를 다시 시작할까요?') {
            & shutdown.exe /r /t 5 | Out-Null
            Write-Info '5초 뒤에 다시 시작합니다.'
        } else {
            Write-Info '나중에 직접 다시 시작해 주세요. 그 전까지는 예전 이름으로 보입니다.'
        }
    }
}

try {
    Invoke-Main $PSScriptRoot
} catch {
    Write-Host ''
    Write-Bad '예상하지 못한 문제가 생겨 멈췄습니다. 아래 내용을 정보 담당에게 보여 주세요.'
    Write-Info $_.Exception.Message
}
Write-Host ''
[void](Read-Host '  엔터를 누르면 창이 닫힙니다')
