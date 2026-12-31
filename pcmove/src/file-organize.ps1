#requires -version 5.1
# 교실 PC 정리 도우미 - 자료 고르기 (폴더를 골라 용도별로 나누고 삭제대기를 모읍니다)
# pc-clean.ps1 의 메뉴 6(정리) · 7(되돌리기)에서 불러 씁니다.
#   -Mode run  : 폴더를 고르고, 계획을 보여 준 뒤 Y 를 누르면 옮긴다
#   -Mode undo : 그 폴더의 정리 기록을 거꾸로 읽어 전부 원래 자리로 되돌린다
# 파일을 지우지 않는다. 고른 폴더 안에서 옮기기만 한다. 저장·전송 없음.
param(
    [string]$Mode = 'run',
    [string]$Folder = '',
    [int]$Year = -1,          # -1 = 물어봄, 0 = 전부, 그 외 = 그 해 파일만
    [string]$SubDirs = '',    # '' = 물어봄, Y / N
    [string]$RuleSet = '',    # '' = 물어봄, school(담임) / subject(비담임·교과전담) / support(비교과) / home(개인용) / custom(분류규칙.txt)
    [switch]$Yes
)
$ErrorActionPreference = 'Stop'
$LastFile = Join-Path $PSScriptRoot 'file-organize-last.txt'
$RuleFile = Join-Path $PSScriptRoot '분류규칙.txt'

function JP { param([string]$a, [string]$b) return (Join-Path $a $b) }
function Exists { param([string]$p) return (Test-Path -LiteralPath $p) }
function Leaf   { param([string]$p) return [IO.Path]::GetFileName($p.TrimEnd('\','/')) }
function Parent { param([string]$p) return [IO.Path]::GetDirectoryName($p.TrimEnd('\','/')) }
function MkDir  { param([string]$p) if (-not (Exists $p)) { [void][IO.Directory]::CreateDirectory($p) } }
function Move-Any {
    param([string]$src, [string]$dst)
    try {
        if (Test-Path -LiteralPath $src -PathType Container) { [IO.Directory]::Move($src, $dst) }
        else { [IO.File]::Move($src, $dst) }
    } catch {
        if ((Exists $src) -and -not (Exists $dst)) { Move-Item -LiteralPath $src -Destination $dst }
        else { throw }
    }
}

# ---------- 폴더 고르기 ----------
function Pick-Folder {
    param([string]$title)
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = $title
        $dlg.ShowNewFolderButton = $false
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { return $dlg.SelectedPath }
        return ''
    } catch {
        $p = Read-Host ($title + ' (폴더를 이 창에 끌어다 놓고 엔터)')
        return $p.Trim().Trim('"')
    }
}
function Norm-Folder {   # 드라이브 전체(D:\)는 끝의 \ 를 남기고, 폴더는 뗀다
    param([string]$f)
    $full = [IO.Path]::GetFullPath($f)
    $rootOf = [IO.Path]::GetPathRoot($full)
    if ($rootOf -and ($full.TrimEnd('\','/') -eq $rootOf.TrimEnd('\','/'))) { return $rootOf }
    return $full.TrimEnd('\','/')
}
function Check-Folder {
    param([string]$f)
    if (-not $f) { Write-Host '폴더를 고르지 않아 그만둡니다.'; return $false }
    if (-not (Test-Path -LiteralPath $f -PathType Container)) { Write-Host "폴더를 찾지 못했습니다: $f" -ForegroundColor Red; return $false }
    $full = Norm-Folder $f
    $trim = $full.TrimEnd('\','/')
    $rootOf = [IO.Path]::GetPathRoot($full)
    $isRoot = ($rootOf -and ($trim -eq $rootOf.TrimEnd('\','/')))
    if ($isRoot) {
        # 드라이브 전체: 윈도우가 깔린 드라이브(C:)만 막는다. D: 같은 자료 드라이브는 된다.
        $sys = ''; if ($env:SystemDrive) { $sys = $env:SystemDrive.TrimEnd('\','/') }
        if (-not $sys -or $trim -ieq $sys) {
            Write-Host "윈도우가 깔린 드라이브($f)는 통째로 정리할 수 없습니다. 윈도우·프로그램 파일이 함께 있어서입니다." -ForegroundColor Red
            Write-Host "바탕 화면, 문서, 다운로드처럼 폴더를 여러 개 골라 주세요. (D: 같은 자료 드라이브는 통째로 고를 수 있습니다)"
            return $false
        }
        return $true
    }
    $bad = @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, $env:USERPROFILE, $env:APPDATA, $env:LOCALAPPDATA) | Where-Object { $_ }
    $inSys = $false
    foreach ($b in $bad) {
        $bb = $b.TrimEnd('\','/')
        if ($trim -ieq $bb) { $inSys = $true }
        if ($bb -ne $env:USERPROFILE -and $trim.StartsWith($bb + '\', [StringComparison]::OrdinalIgnoreCase)) { $inSys = $true }
    }
    if ($inSys) {
        Write-Host "이 폴더는 정리할 수 없습니다 (윈도우·프로그램 폴더, 사용자 폴더 자체): $f" -ForegroundColor Red
        return $false
    }
    return $true
}

# ---------- 분류 규칙 (위에서부터 먼저 맞는 것이 이긴다) ----------
$C01='01 수업자료'; $C02='02 평가·생기부'; $C03='03 학급경영'; $C04='04 학교업무'
$C05='05 정보·기기 업무'; $C06='06 행사'; $C07='07 연수·겸직'; $C08='08 개인'
$C10='10 사진·영상'; $C11='11 프로그램·설치파일'; $C99='99 미분류'

$Rules = @(
    @('가족관계증명서|주민등록등본|계좌번호|차트번호|응시표|이름도장', $C08),
    @('겸직|APLS|강사카드|이수증|수강확인증|직무연수', $C07),
    @('전자칠판|화이트보드|스마트보드|인터렉티브|정보\(AI|AI교육|AI.?디지털|인공지능|코딩|정보통신윤리|정보보안|개인정보|2단계 인증|비밀번호 재설정|PC 구매|불용물품|아이북|스마트 ?단말|노트북|인터넷통신비|디지털|딥페이크|선호도평가표|평가표_위원용|물품선정|아이디,비번|컴퓨터화면|정보교육|정보 교과', $C05),
    @('정량평가|자기실적|근무실적|운영.?평가|학교평가|만족도|업무분장|예산|성과상여|여비|^서약서|비상연락망|학교운영위원회|학교장추천|부서별 협의|학습준비물|교육활동 운영 계획|위임장|희망 도서|우수과학어린이|과학교육 종합계획|견적서|거래명세서|현금영수증|기간제', $C04),
    @('드림콘서트|교지|원고|뮤지컬|공익광고|학예회|사회자|큐시트|임원 선거', $C06),
    @('평가기준|평가 ?계획|학생평가|평가\(|평가지|진단평가|모의고사|G형|행발|생활기록부|나이스 입력|통지표|상담기록|건강기록부|형성평가|컨퍼런스 평가', $C02),
    @('교과서|학습지|활동지|차시|단원|수학|국어|사회|도덕|음악|music_|미술|영어|과학|역사노트|픽토그램|개러지밴드|가사|칼림바|베토벤|Monster|약수|약분|공배수|인권|배리어프리|어울림|성교육|보건교육|불조심|문장성분|방탈출|생활예절', $C01),
    @('시간표|보결|출결|결석|체험학습|학급|청소용품|통학|텀블러|우유급식|학사일정|학사달력|알림장|낙서장|교육과정|새학기|환영판|스승의날|동아리|모둠|반편성|두드림|개별화|자아존중감|책임규약|방학|국도사수과|^\d-\d{1,2}-\d\d-|^\d학년 ?\d{1,2}반|생존수영|댓글', $C03),
    @('^KakaoTalk_\d+', $C10),
    @('계획|안내|경상남도교육청|서식|양식|명단|현황|규정|협의', $C04)
)
$Subjects = @(
    @('국어|문장성분', '국어'),
    @('수학|약수|약분|공배수|방탈출|수의 범위', '수학'),
    @('사회|역사노트|삼국|신라|구석기', '사회'),
    @('과학', '과학'),
    @('도덕|인권', '도덕'),
    @('음악|music_|개러지밴드|가사|칼림바|베토벤', '음악'),
    @('미술|픽토그램', '미술'),
    @('영어|Monster', '영어'),
    @('불조심', '불조심한마당')
)
function Classify-School {
    param([string]$name)
    foreach ($r in $Rules) {
        if ($name -match $r[0]) {
            if ($r[1] -eq $C01) {
                foreach ($s in $Subjects) { if ($name -match $s[0]) { return (JP $C01 $s[1]) } }
                return (JP $C01 '창체·기타')
            }
            return $r[1]
        }
    }
    if ($name -match '\.(jpe?g|png|heic|bmp|webp|mp4|mov|avi|mkv)$') { return $C10 }
    if ($name -match '\.(exe|msi)$') { return $C11 }
    return $C99
}

# ---------- 개인용 · 내 규칙 (한 줄에 "폴더이름 = 낱말, 낱말, .확장자", 위에서부터 먼저 맞는 줄) ----------
$HomeText = @'
01 증명·서류 = 증명서, 등본, 초본, 계약서, 신청서, 확인서, 동의서, 여권, 신분증, 이력서, 자기소개서
02 가계·영수증 = 영수증, 명세서, 청구서, 고지서, 보험, 세금, 연말정산, 견적, 거래내역
03 여행 = 항공권, 숙소, 바우처, 여행, 티켓
04 문서 = .hwp, .hwpx, .doc, .docx, .pdf, .txt, .rtf, .pages
05 표·발표 = .xls, .xlsx, .xlsm, .csv, .numbers, .ppt, .pptx, .key
06 사진 = .jpg, .jpeg, .png, .heic, .bmp, .webp, .raw, .tif, .tiff
07 영상 = .mp4, .mov, .avi, .mkv, .wmv
08 음악·녹음 = .mp3, .wav, .m4a, .flac
09 압축 = .zip, .7z, .rar, .alz, .egg
10 프로그램·설치파일 = .exe, .msi
'@
# ---------- 학교용 · 비담임(교과전담) ----------
$SubjectText = @'
08 개인 = 가족관계증명서, 주민등록등본, 계좌번호, 응시표, 이름도장
07 연수·겸직 = 겸직, 강사카드, 이수증, 수강확인증, 직무연수
04 학교업무 = 정량평가, 자기실적, 근무실적, 업무분장, 예산, 성과상여, 여비, 비상연락망, 학교운영위원회, 견적서, 만족도
02 평가·세특 = 평가기준, 평가계획, 평가 계획, 수행평가, 평가지, 진단평가, 형성평가, 세특, 교과학습발달, 성취기준, 채점, 문항
03 교과실·기자재 = 과학실, 실험실, 준비물, 교구, 기자재, 악기, 체육관, 체육창고, 영어실, 음악실, 미술실, 컴퓨터실, 물품, 약품
05 행사·대회 = 대회, 운동회, 체육대회, 스포츠클럽, 발표회, 학예회, 공연, 전시회, 캠프, 페스티벌
01 수업자료/체육 = 체육, 뉴스포츠, 줄넘기, 피구, 축구, 배구, 농구, 육상, 수영, paps, 표현활동
01 수업자료/영어 = 영어, english, phonics, 파닉스
01 수업자료/과학 = 과학, 실험, 관찰, 탐구
01 수업자료/음악 = 음악, 악보, 가사, 리코더, 칼림바, 합주, 국악
01 수업자료/미술 = 미술, 그리기, 만들기, 픽토그램, 판화
01 수업자료/실과 = 실과, 코딩, 엔트리, 로봇, 목공, 바느질
01 수업자료/도덕 = 도덕, 인권
01 수업자료/국어 = 국어
01 수업자료/수학 = 수학
01 수업자료/사회 = 사회, 역사
01 수업자료/기타 = 교과서, 학습지, 활동지, 차시, 단원, 지도안, 수업
04 학교업무 = 계획, 안내, 교육청, 서식, 양식, 명단, 현황, 규정, 협의, 공문
10 사진·영상 = .jpg, .jpeg, .png, .heic, .bmp, .webp, .mp4, .mov, .avi, .mkv
11 프로그램·설치파일 = .exe, .msi
'@
# ---------- 학교용 · 비교과(보건 · 영양 · 사서 · 상담) ----------
#   네 자리의 폴더를 한 세트에 다 담았다. 내 일과 상관없는 폴더는 맞는 파일이 없어서 만들어지지 않는다.
$SupportText = @'
08 개인 = 가족관계증명서, 주민등록등본, 계좌번호, 응시표, 이름도장
07 연수·겸직 = 겸직, 강사카드, 이수증, 수강확인증, 직무연수
05 학교업무 = 정량평가, 자기실적, 근무실적, 업무분장, 예산, 성과상여, 여비, 비상연락망, 학교운영위원회, 견적서
01 보건/건강검진·검사 = 건강검진, 건강검사, 신체검사, 구강검진, 시력검사, 소변검사, 결핵, 별도검사, 신체발달
01 보건/감염병 = 감염병, 코로나, 독감, 인플루엔자, 수두, 방역, 소독, 예방접종
01 보건/보건교육 = 보건교육, 성교육, 흡연, 금연, 음주, 약물, 심폐소생, 응급처치
01 보건/보건실 운영 = 보건일지, 보건실, 투약, 의약품, 약품, 요양호, 건강기록, 응급, 안전공제
02 급식/식단·식재료 = 식단, 식재료, 발주, 검수, 급식일지, 레시피, 조리
02 급식/위생·안전 = 위생, haccp, 알레르기, 식중독, 보존식
02 급식/영양·식생활교육 = 영양교육, 식생활, 영양상담, 편식
02 급식/급식 운영 = 급식, 잔반, 우유
03 도서관/장서·구입 = 수서, 장서, 도서구입, 도서 구입, 희망도서, 희망 도서, 폐기도서, 도서목록
03 도서관/독서교육·행사 = 독서, 독후, 작가, 북토크, 책읽기, 낭독
03 도서관/도서관 운영 = 도서관, 대출, dls, 도서부, 사서
04 상담/상담 기록 = 상담일지, 상담기록, 상담 기록, 사례, 위기
04 상담/검사·심리 = 정서행동, 심리검사, 검사결과, 특성검사
04 상담/프로그램·교육 = 집단상담, 또래상담, 생명존중, 자살예방, 학교폭력, wee, 위클래스, 상담
05 학교업무 = 계획, 안내, 교육청, 서식, 양식, 명단, 현황, 규정, 협의, 공문
10 사진·영상 = .jpg, .jpeg, .png, .heic, .bmp, .webp, .mp4, .mov, .avi, .mkv
11 프로그램·설치파일 = .exe, .msi
'@
function Parse-Rules {   # 글 → 규칙 목록. 폴더 이름에 못 쓰는 글자는 뺀다
    param([string]$text)
    $out = New-Object System.Collections.ArrayList
    foreach ($line in ($text -split "`r?`n")) {
        $t = $line.Trim()
        if (-not $t -or $t.StartsWith('#')) { continue }
        $i = $t.IndexOf('=')
        if ($i -lt 1) { continue }
        # 폴더이름에 / 를 쓰면 하위 폴더가 된다 (예: 수업자료/체육)
        $parts = @()
        foreach ($seg in ($t.Substring(0, $i) -split '/')) {
            $seg = ($seg -replace '[\\:*?"<>|]', ' ').Trim().TrimEnd('.').Trim()
            if ($seg -and $seg -ne '..') { $parts += $seg }
        }
        if ($parts.Count -eq 0 -or $parts[0] -eq '삭제대기') { continue }
        $dst = $parts -join [IO.Path]::DirectorySeparatorChar
        $words = @(); $exts = @()
        foreach ($w in ($t.Substring($i + 1) -split ',')) {
            $w = $w.Trim().ToLower()
            if (-not $w) { continue }
            if ($w -match '^\.[a-z0-9]{1,8}$') { $exts += $w } else { $words += $w }
        }
        if ($words.Count + $exts.Count -eq 0) { continue }
        [void]$out.Add([pscustomobject]@{ Dst = $dst; Words = $words; Exts = $exts })
    }
    return ,$out
}
function Read-TextSmart {   # 메모장이 UTF-8 로 저장했든 ANSI(한글 윈도우)로 저장했든 읽는다
    param([string]$path)
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { return [Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3) }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) { return [Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2) }
    try { return (New-Object Text.UTF8Encoding($false, $true)).GetString($bytes) } catch { }
    try { return [Text.Encoding]::GetEncoding(949).GetString($bytes) } catch { return [Text.Encoding]::Default.GetString($bytes) }
}
$GenericRules = $null
function Classify-Generic {
    param([string]$name, [bool]$isDir)
    $low = $name.ToLower()
    $ext = ''; if (-not $isDir) { $ext = [IO.Path]::GetExtension($low) }
    foreach ($r in $GenericRules) {
        foreach ($w in $r.Words) { if ($low.Contains($w)) { return $r.Dst } }
        if ($ext -and ($r.Exts -contains $ext)) { return $r.Dst }
    }
    return $C99
}
function Classify {
    param([string]$name, [bool]$isDir = $false)
    if ($RuleSet -eq 'school') { return (Classify-School $name) }
    return (Classify-Generic $name $isDir)
}
$SampleRules = @'
# 교실PC정리도우미 - 내 분류 규칙
#   폴더이름 = 낱말, 낱말, .확장자
#   위에서부터 보고 먼저 맞는 줄로 갑니다. 안 맞으면 [99 미분류]. # 으로 시작하는 줄은 설명입니다.

01 증명·서류 = 증명서, 등본, 계약서, 신청서, 확인서
02 가계 = 영수증, 명세서, 청구서, 고지서, 보험
03 문서 = .hwp, .hwpx, .doc, .docx, .pdf, .txt, .xls, .xlsx, .ppt, .pptx
04 사진 = .jpg, .jpeg, .png, .heic
05 영상 = .mp4, .mov
'@
function Load-RuleSet {   # 고른 기준을 읽어 둔다. 못 읽으면 $false
    if ($RuleSet -eq 'school') { return $true }
    if ($RuleSet -eq 'home') { $script:GenericRules = Parse-Rules $HomeText; return $true }
    if ($RuleSet -eq 'subject') { $script:GenericRules = Parse-Rules $SubjectText; return $true }
    if ($RuleSet -eq 'support') { $script:GenericRules = Parse-Rules $SupportText; return $true }
    if (-not (Exists $RuleFile)) {
        try { [IO.File]::WriteAllText($RuleFile, ($SampleRules -replace "`r?`n", "`r`n"), (New-Object Text.UTF8Encoding($true))) } catch { }
        Write-Host "분류규칙.txt 가 없어서 보기 파일을 만들었습니다: $RuleFile" -ForegroundColor Yellow
    }
    if (-not $Yes) {
        $a = Read-Host "분류규칙.txt 를 메모장으로 열어 고칠까요? (Y = 열기 / 엔터 = 지금 내용대로)"
        if ($a -match '^[Yy]') {
            try { Start-Process -FilePath 'notepad.exe' -ArgumentList ('"' + $RuleFile + '"') -Wait } catch { Write-Host '메모장을 열지 못했습니다. 파일을 직접 열어 고쳐 주세요.' }
        }
    }
    if (-not (Exists $RuleFile)) { Write-Host "분류규칙.txt 를 찾지 못했습니다: $RuleFile" -ForegroundColor Red; return $false }
    $script:GenericRules = Parse-Rules (Read-TextSmart $RuleFile)
    if ($GenericRules.Count -eq 0) { Write-Host '분류규칙.txt 에 쓸 수 있는 규칙이 없습니다. "폴더이름 = 낱말, .확장자" 모양으로 적어 주세요.' -ForegroundColor Red; return $false }
    Write-Host ("내 규칙 {0} 줄을 읽었습니다: {1}" -f $GenericRules.Count, (($GenericRules | ForEach-Object { $_.Dst }) -join ', '))
    return $true
}
# 학생·학부모 개인정보가 들어 있을 법한 이름 (옮기기 전에 꼭 열어 볼 파일)
$PiiRule = '명렬|명부|일람표|상담|연락처|연락망|주소록|주민등록|가족관계|생활기록부|행발|행동특성|통지표|건강기록|진단평가결과|성적|사례관리|개별화|학생 ?사진|졸업앨범|동의서|계좌'
function Test-Pii { param([string]$name) return ($name -match $PiiRule) }

# ---------- 계획 만들기 ----------
$Plan = New-Object System.Collections.ArrayList
function Add-Plan {
    param([string]$src, [string]$dstDir, [string]$kind, [string]$why)
    [void]$Plan.Add([pscustomobject]@{ Src=$src; DstDir=$dstDir; Kind=$kind; Why=$why })
}
function Build-Plan {
    foreach ($it in (Get-ChildItem -LiteralPath $Folder -Force)) {
        $n = $it.Name
        if ($it.FullName -eq $Root -or $it.FullName -eq $Trash) { continue }
        if ($it.Attributes -band ([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System)) { continue }
        if ($it.PSIsContainer) {
            if ($SubDirs -ne 'Y') { continue }
            if ($it.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($n -match '^\d{4} 정리$|^전체 정리$|^삭제대기$') { continue }
            # 프로그램 폴더(exe·dll 이 바로 들어 있음)와 이름으로 판단 안 되는 폴더는 그대로 둔다
            if (Get-ChildItem -LiteralPath $it.FullName -Force -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '\.(exe|dll)$' } | Select-Object -First 1) { continue }
            $c = Classify $n $true
            if ($c -eq $C99 -or $c -eq $C10 -or $c -eq $C11) { continue }
            Add-Plan $it.FullName (JP $Root $c) 'dir' '폴더(이름 규칙)'
            continue
        }
        if ($n -match '^desktop\.ini$|\.lnk$|^정리_기록\.csv$|^정리계획_미리보기\.csv$|^file-organize(-last)?\.(ps1|txt)$|^분류규칙\.txt$|^pc-clean\.ps1$|^교실PC정리도우미\.bat$') { continue }
        if ($Year -gt 0 -and $it.LastWriteTime.Year -ne $Year -and $it.CreationTime.Year -ne $Year) { continue }

        if ($n -match '^Snipaste_.*\.png$|^clip_\d+.*\.bmp$|^스크린샷 |^Screenshot[ _]|\.gif$|^temp_\d+|^~\$') {
            Add-Plan $it.FullName (JP $Trash '캡처·임시') 'file' '캡처·임시 파일'; continue
        }
        if ($n -match '\.zip$') {
            $sib = JP $Folder ([IO.Path]::GetFileNameWithoutExtension($n))
            if (Test-Path -LiteralPath $sib -PathType Container) {
                Add-Plan $it.FullName (JP $Trash '대용량 사본') 'file' '압축 푼 폴더가 옆에 있는 zip'; continue
            }
        }
        Add-Plan $it.FullName (JP $Root (Classify $n)) 'file' '이름 규칙'
    }
    # 내용이 완전히 같은 파일(해시 일치)은 하나만 남기고 삭제대기로
    $cands = New-Object System.Collections.ArrayList
    foreach ($p in $Plan) {
        if ($p.Kind -eq 'file' -and -not $p.DstDir.StartsWith($Trash)) {
            $fi = Get-Item -LiteralPath $p.Src -Force
            [void]$cands.Add([pscustomobject]@{ Path=$fi.FullName; Len=$fi.Length; Name=$fi.Name; P=$p })
        }
    }
    foreach ($g in ($cands | Group-Object Len | Where-Object { $_.Count -gt 1 -and [int64]$_.Name -gt 0 })) {
        $hs = foreach ($c in $g.Group) {
            $h = (Get-FileHash -LiteralPath $c.Path -Algorithm SHA256).Hash
            $c | Add-Member -NotePropertyName Hash -NotePropertyValue $h -PassThru
        }
        foreach ($hg in ($hs | Group-Object Hash | Where-Object { $_.Count -gt 1 })) {
            $sorted = $hg.Group | Sort-Object `
                @{ Expression = { $_.Name -match '\(\d+\)|^TalkFile_| - 복사본' } }, `
                @{ Expression = { $_.Name.Length } }, Name
            $keep = $sorted[0]
            foreach ($d in ($sorted | Select-Object -Skip 1)) {
                $d.P.DstDir = JP $Trash '중복'
                $d.P.Why = '내용 동일: ' + $keep.Name
            }
        }
    }
}

# ---------- 옮기기 ----------
function Unique-Dest {
    param([string]$dir, [string]$name)
    $t = JP $dir $name
    if (-not (Exists $t)) { return $t }
    $base = [IO.Path]::GetFileNameWithoutExtension($name)
    $ext  = [IO.Path]::GetExtension($name)
    for ($i = 2; $i -lt 1000; $i++) {
        $t = JP $dir ("{0} ({1}){2}" -f $base, $i, $ext)
        if (-not (Exists $t)) { return $t }
    }
    throw "이름을 정할 수 없음: $name"
}
function Write-Log {
    param([string]$src, [string]$dst)
    $line = '"' + $src.Replace('"','""') + '","' + $dst.Replace('"','""') + '"'
    Add-Content -LiteralPath $LogPath -Value $line -Encoding UTF8
}
function Set-Paths {
    $script:Folder  = Norm-Folder $Folder
    $script:Trash   = JP $Folder '삭제대기'
    $script:LogPath = JP $Folder '정리_기록.csv'
    $script:Preview = JP $Folder '정리계획_미리보기.csv'
}
function Run-One {
    param([string]$f)
    $script:Folder = $f
    Set-Paths
    $Plan.Clear()
    Write-Host ""
    Write-Host "정리할 곳: $Folder" -ForegroundColor Cyan
    if (Exists $LogPath) {
        Write-Host "이 폴더는 이미 정리한 기록이 있습니다: $LogPath" -ForegroundColor Yellow
        Write-Host "다시 정리하려면 먼저 메뉴 7(되돌리기)을 하거나 그 기록 파일의 이름을 바꿔 주세요."
        return
    }
    if ($Year -gt 0) { $script:Root = JP $Folder ("{0} 정리" -f $Year) } else { $script:Root = JP $Folder '전체 정리' }

    Write-Host "파일을 살펴보는 중입니다..." -ForegroundColor Cyan
    Build-Plan
    if ($Plan.Count -eq 0) { Write-Host "옮길 것이 없습니다."; return }

    $rows = foreach ($p in $Plan) {
        $pii = ''; if (@('school','subject','support') -contains $RuleSet -and (Test-Pii (Leaf $p.Src))) { $pii = '확인' }
        [pscustomobject]@{ '종류'=$p.Kind; '원래 위치'=$p.Src; '옮길 폴더'=$p.DstDir; '이유'=$p.Why; '개인정보 확인'=$pii }
    }
    $rows | Export-Csv -LiteralPath $Preview -NoTypeInformation -Encoding UTF8
    Write-Host ""
    Write-Host "== 정리 계획 ==" -ForegroundColor Green
    $Plan | Group-Object { if ($_.DstDir.StartsWith($Trash)) { '삭제대기\' + (Leaf $_.DstDir) } else { ($_.DstDir.Substring($Root.Length).TrimStart('\','/') -split '[\\/]')[0] } } |
        Sort-Object Name | ForEach-Object { Write-Host ("  {0,-28} {1,4} 개" -f $_.Name, $_.Count) }
    Write-Host ""
    $piiN = @($rows | Where-Object { $_.'개인정보 확인' }).Count
    if ($piiN -gt 0) { Write-Host ("  [주의] 이름으로 보아 학생·학부모 개인정보가 들어 있을 수 있는 것: {0} 개 (목록의 '개인정보 확인' 칸)" -f $piiN) -ForegroundColor Yellow; Write-Host "" }
    Write-Host "자세한 목록: $Preview"
    Write-Host "정리 폴더  : $Root"
    Write-Host "삭제대기   : $Trash"
    Write-Host ""
    if (-not $Yes) {
        $ans = Read-Host "이대로 옮길까요? (Y = 진행 / 그 외 = 취소)"
        if ($ans -notmatch '^[Yy]') { Write-Host "취소했습니다. 아무것도 옮기지 않았습니다."; return }
    }
    Set-Content -LiteralPath $LogPath -Value '"Src","Dst"' -Encoding UTF8
    $script:Done += $Folder
    try { Set-Content -LiteralPath $LastFile -Value $script:Done -Encoding UTF8 } catch { }
    $ok = 0; $fail = 0
    foreach ($p in $Plan) {
        try {
            if (-not (Exists $p.Src)) { continue }
            MkDir $p.DstDir
            $dst = Unique-Dest $p.DstDir (Leaf $p.Src)
            Move-Any $p.Src $dst
            Write-Log $p.Src $dst
            $ok++
        } catch {
            $fail++
            Write-Host ("  실패: {0}  ({1})" -f $p.Src, $_.Exception.Message) -ForegroundColor Red
        }
    }
    Write-Host ""
    Write-Host ("옮김 {0} 개, 실패 {1} 개" -f $ok, $fail) -ForegroundColor Green
}
function Do-Run {
    # 정리할 곳을 여러 개 고를 수 있다. (-Folder 로 줄 때는 | 로 나눈다)
    $list = New-Object System.Collections.ArrayList
    if ($Folder) {
        foreach ($f in ($Folder -split '\|')) { if ($f.Trim()) { if (Check-Folder $f.Trim()) { [void]$list.Add((Norm-Folder $f.Trim())) } } }
    } else {
        while ($true) {
            $title = '정리할 폴더를 고르세요 (D: 같은 자료 드라이브는 통째로 고를 수 있습니다)'
            if ($list.Count -gt 0) { $title = '더 정리할 폴더를 고르세요' }
            $f = Pick-Folder $title
            if (-not $f) { if ($list.Count -eq 0) { Write-Host '폴더를 고르지 않아 그만둡니다.'; return }; break }
            if (Check-Folder $f) {
                $n = Norm-Folder $f
                if ($list -contains $n) { Write-Host "이미 고른 곳입니다: $n" } else { [void]$list.Add($n) }
            }
            Write-Host ""
            Write-Host "지금까지 고른 곳:" -ForegroundColor Cyan
            foreach ($x in $list) { Write-Host "  - $x" }
            $a = Read-Host "더 고를까요? (Y = 더 고르기 / 엔터 = 이대로 시작)"
            if ($a -notmatch '^[Yy]') { break }
        }
    }
    if ($list.Count -eq 0) { return }
    if ($Year -lt 0) {
        $ty = (Get-Date).Year
        $a = Read-Host "몇 년도 파일을 정리할까요? (엔터 = 연도 상관없이 전부, 예: $ty)"
        if ($a -match '^\s*$') { $script:Year = 0 } elseif ($a -match '^\s*(\d{1,4})\s*$') { $script:Year = [int]$Matches[1] } else { Write-Host '숫자가 아니라서 그만둡니다.'; return }
    }
    if (-not $SubDirs) {
        $a = Read-Host "하위 폴더도 이름을 보고 통째로 옮길까요? (Y = 옮김 / 엔터 = 낱개 파일만)"
        if ($a -match '^[Yy]') { $script:SubDirs = 'Y' } else { $script:SubDirs = 'N' }
    }
    if (-not $RuleSet) {
        Write-Host ""
        Write-Host "어떤 기준으로 나눌까요?" -ForegroundColor Cyan
        Write-Host "  1. 학교용 · 담임     - 수업자료 · 평가·생기부 · 학급경영 · 학교업무 ..."
        Write-Host "  2. 학교용 · 비담임   - 교과전담: 과목별 수업자료 · 평가·세특 · 교과실·기자재 · 행사·대회 ..."
        Write-Host "  3. 학교용 · 비교과   - 보건 · 급식 · 도서관 · 상담 (맡은 일에 맞는 폴더만 생깁니다)"
        Write-Host "  4. 개인용            - 증명·서류 · 가계 · 문서 · 사진 · 영상 ..."
        Write-Host "  5. 내 규칙           - 분류규칙.txt 에 적은 대로"
        $a = (Read-Host "번호 (엔터 = 1 담임)").Trim()
        switch ($a) { '2' { $script:RuleSet = 'subject' } '3' { $script:RuleSet = 'support' } '4' { $script:RuleSet = 'home' } '5' { $script:RuleSet = 'custom' } default { $script:RuleSet = 'school' } }
    }
    if (-not (Load-RuleSet)) { return }
    $script:Done = @()
    foreach ($f in $list) { Run-One $f }
    Write-Host ""
    Write-Host "끝났습니다. 되돌리려면 도우미 메뉴 7 을 누르세요. 파일은 지우지 않았습니다." -ForegroundColor Green
    Write-Host "이름만 보고 나눈 것이니, 옮겨 갈 폴더는 한 번 열어 보고 가져가 주세요."
}
function Remove-EmptyTree {
    param([string]$dir)
    if (-not (Exists $dir)) { return }
    foreach ($s in (Get-ChildItem -LiteralPath $dir -Directory -Force)) { Remove-EmptyTree $s.FullName }
    if (-not (Get-ChildItem -LiteralPath $dir -Force | Select-Object -First 1)) { Remove-Item -LiteralPath $dir }
}
function Undo-One {
    param([string]$f, [bool]$quiet)
    $script:Folder = $f
    Set-Paths
    if (-not (Exists $LogPath)) { Write-Host "이 폴더에는 정리 기록이 없습니다. 되돌릴 것이 없습니다: $Folder"; return }
    $log = @(Import-Csv -LiteralPath $LogPath -Encoding UTF8)
    Write-Host ("{0} 에서 {1} 개를 원래 자리로 되돌립니다." -f $Folder, $log.Count)
    if (-not $Yes -and -not $quiet) {
        $ans = Read-Host "진행할까요? (Y = 진행 / 그 외 = 취소)"
        if ($ans -notmatch '^[Yy]') { Write-Host "취소했습니다."; return }
    }
    $ok = 0; $fail = 0; $roots = @{}
    for ($i = $log.Count - 1; $i -ge 0; $i--) {
        $r = $log[$i]
        try {
            if (-not (Exists $r.Dst)) { throw "옮긴 자리에 파일이 없음" }
            if (Exists $r.Src) { throw "원래 자리에 같은 이름이 이미 있음" }
            MkDir (Parent $r.Src)
            Move-Any $r.Dst $r.Src
            $rel = $r.Dst.Substring($Folder.Length).TrimStart('\','/')
            $roots[(JP $Folder (($rel -split '[\\/]')[0]))] = 1
            $ok++
        } catch {
            $fail++
            Write-Host ("  실패: {0}  ({1})" -f $r.Dst, $_.Exception.Message) -ForegroundColor Red
        }
    }
    if ($fail -eq 0) {
        foreach ($d in $roots.Keys) { Remove-EmptyTree $d }
        Remove-Item -LiteralPath $LogPath
        if (Exists $Preview) { Remove-Item -LiteralPath $Preview }
    }
    Write-Host ("되돌림 {0} 개, 실패 {1} 개" -f $ok, $fail) -ForegroundColor Green
}
function Do-Undo {
    if ($Folder) {
        foreach ($f in ($Folder -split '\|')) { if ($f.Trim() -and (Check-Folder $f.Trim())) { Undo-One (Norm-Folder $f.Trim()) $false } }
        return
    }
    $last = @()
    if (Exists $LastFile) {
        $last = @(Get-Content -LiteralPath $LastFile -Encoding UTF8 | Where-Object { $_ -and $_.Trim() -and (Exists (JP $_.Trim() '정리_기록.csv')) } | ForEach-Object { $_.Trim() })
    }
    if ($last.Count -gt 0) {
        Write-Host "마지막으로 정리한 곳:" -ForegroundColor Cyan
        foreach ($x in $last) { Write-Host "  - $x" }
        $go = $Yes
        if (-not $go) { $a = Read-Host "여기를 모두 되돌릴까요? (Y = 모두 되돌리기 / 그 외 = 다른 폴더 고르기)"; $go = ($a -match '^[Yy]') }
        if ($go) { foreach ($x in $last) { Undo-One $x $true }; return }
    }
    $f = Pick-Folder '되돌릴 폴더(정리했던 폴더)를 고르세요'
    if (-not (Check-Folder $f)) { return }
    Undo-One (Norm-Folder $f) $false
}

if ($Mode -eq 'undo') { Do-Undo } else { Do-Run }
