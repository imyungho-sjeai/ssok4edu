param([ValidateSet(5,6,7,8,9)][int]$Mode=6,[string]$JobDir,[switch]$Probe,[ValidateRange(1024,65535)][int]$Port=9222)
$ErrorActionPreference='Stop'
$utf=[Text.UTF8Encoding]::new($false)
$script:sequence=0
$script:socket=$null
$script:runningToken=$null
function Publish([string]$name,[string]$value){
    for($attempt=0;$attempt -lt 12;$attempt++){
        try{
            [IO.File]::WriteAllText((Join-Path $JobDir "$name.tmp"),$value,$utf)
            Move-Item -LiteralPath (Join-Path $JobDir "$name.tmp") -Destination (Join-Path $JobDir $name) -Force
            return
        }catch{
            if($attempt -eq 11){throw}
            Start-Sleep -Milliseconds 40
        }
    }
}
function Connect-Page($page){
    if($page -is [Array] -or $page.webSocketDebuggerUrl -isnot [string]){throw 'CDP 탭 주소를 단일 항목으로 확인하지 못했습니다.'}
    $address=[Uri]$page.webSocketDebuggerUrl
    if($address.Scheme -ne 'ws' -or $address.Host -notin @('127.0.0.1','localhost') -or $address.Port -ne $Port){throw 'CDP 로컬 연결 주소를 확인하세요.'}
    $script:socket=[Net.WebSockets.ClientWebSocket]::new()
    $cancel=[Threading.CancellationTokenSource]::new(4000)
    try{[void]$script:socket.ConnectAsync($address,$cancel.Token).GetAwaiter().GetResult()}finally{$cancel.Dispose()}
}
function Close-Page{
    if($script:socket){$script:socket.Dispose();$script:socket=$null}
}
function Evaluate([string]$expression){
    $script:sequence++
    $id=$script:sequence
    $json=@{id=$id;method='Runtime.evaluate';params=@{expression=$expression;returnByValue=$true;awaitPromise=$true}}|ConvertTo-Json -Depth 20 -Compress
    $bytes=$utf.GetBytes($json)
    $cancel=[Threading.CancellationTokenSource]::new(6000)
    try{
        [void]$script:socket.SendAsync([ArraySegment[byte]]::new($bytes),[Net.WebSockets.WebSocketMessageType]::Text,$true,$cancel.Token).GetAwaiter().GetResult()
        do{
            $memory=[IO.MemoryStream]::new()
            try{
                do{
                    $buffer=[byte[]]::new(65536)
                    $received=$script:socket.ReceiveAsync([ArraySegment[byte]]::new($buffer),$cancel.Token).GetAwaiter().GetResult()
                    if($received.MessageType -eq [Net.WebSockets.WebSocketMessageType]::Close){throw 'CDP 연결이 닫혔습니다.'}
                    $memory.Write($buffer,0,$received.Count)
                    if($memory.Length -gt 16777216){throw 'CDP 응답이 너무 큽니다.'}
                }until($received.EndOfMessage)
                $reply=$utf.GetString($memory.ToArray())|ConvertFrom-Json
            }finally{$memory.Dispose()}
        }until($reply.id -eq $id)
        if($reply.error -or $reply.result.exceptionDetails){throw 'CDP 화면 실행 오류입니다. 현재 탭을 확인하세요.'}
        return $reply.result.result.value
    }finally{$cancel.Dispose()}
}
function Run-Cdp{
    if($Mode -eq 9){return 'CDP의 쇼핑몰 대조는 아직 지원하지 않습니다. Win+9은 설정에서 Extension 모드로 사용하세요.'}
    try{$response=Invoke-RestMethod -Uri "http://127.0.0.1:$Port/json/list" -TimeoutSec 3}catch{throw 'CDP 전용 브라우저에 연결되지 않았습니다. 설정의 [전용 브라우저 열기]로 실행한 뒤 에듀파인 탭에서 다시 누르세요.'}
    # Windows PowerShell returns a REST JSON array as one pipeline object.
    # Iterate the response itself so every connection receives exactly one page.
    $pages=@(foreach($entry in $response){
        if($entry.type -eq 'page' -and $entry.url -is [string] -and $entry.url -match '^https://klef\.[a-z]{3}\.go\.kr/'){$entry}
    })
    $active=@()
    foreach($page in $pages){
        try{
            Connect-Page $page
            $focus=Evaluate '({focus:document.hasFocus(),hidden:document.hidden,origin:location.origin})'
            if($focus.focus -and !$focus.hidden){$active+=@{page=$page;origin=$focus.origin}}
        }finally{Close-Page}
    }
    if($active.Count -ne 1){throw 'CDP 전용 브라우저의 에듀파인 업무 탭 한 개를 앞에 표시하세요. 일반 브라우저 탭과는 별도입니다.'}
    Connect-Page $active[0].page
    $engine=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'engine.js'),$utf)
    $token=[guid]::NewGuid().ToString('N')
    $job=@{mode=$Mode;origin=$active[0].origin;token=$token}
    if($Probe){$job.preview=$true;return 'CDP 직접 연결 확인 · '+(Evaluate ($engine+';runSSOK('+($job|ConvertTo-Json -Depth 8 -Compress)+')'))}
    if($Mode -eq 5){
        $lines=[IO.File]::ReadAllLines((Join-Path $JobDir 'quote.tsv'),$utf)
        if($lines.Length -eq 1 -and $lines[0] -eq 'template'){
            $job.quote=@{kind='template';templates=@([IO.File]::ReadAllText((Join-Path $JobDir 'templates.json'),$utf)|ConvertFrom-Json)}
        }else{
            if($lines.Length -lt 2 -or $lines[0] -notin @('all','items','cause')){throw '품목 자료 오류'}
            $overview=if($lines[0] -eq 'all'){[IO.File]::ReadAllText((Join-Path $JobDir 'overview.txt'),$utf)}else{''}
            $job.quote=@{kind=$lines[0];overview=$overview;rows=@($lines[1..($lines.Length-1)])}
        }
    }
    if(Test-Path -LiteralPath (Join-Path $JobDir 'cancel')){return '사용자가 중지했습니다.'}
    Publish 'status' 'CDP 직접 연결 · 업무 화면 확인 중'
    $errorText=Evaluate ($engine+';runSSOK('+($job|ConvertTo-Json -Depth 8 -Compress)+')')
    if($errorText){return $errorText}
    $script:runningToken=$token
    $until=(Get-Date).AddMinutes(22)
    while((Get-Date) -lt $until){
        if(Test-Path -LiteralPath (Join-Path $JobDir 'cancel')){return '사용자가 중지했습니다.'}
        $output='null'
        if(Test-Path -LiteralPath (Join-Path $JobDir 'output')){
            $output=ConvertTo-Json -InputObject ([IO.File]::ReadAllText((Join-Path $JobDir 'output'),$utf)) -Compress
            Remove-Item -LiteralPath (Join-Path $JobDir 'output')
        }
        $poll='(()=>{const s=window.__ssokCard;if(!s||s.token!=='+($token|ConvertTo-Json -Compress)+')return {done:"CDP 업무 화면이 변경되었습니다."};s.deadline=Date.now()+12000;const output='+$output+';if(output!==null){delete s.input;s.output=output}return {status:s.status||"",input:s.input||"",done:s.done||""}})()'
        $state=Evaluate $poll
        if($state.status){Publish 'status' ('CDP · '+$state.status)}
        if($state.input -and !(Test-Path -LiteralPath (Join-Path $JobDir 'input'))){Publish 'input' $state.input}
        if($state.done){return $state.done}
        Start-Sleep -Milliseconds 180
    }
    return 'CDP 작업 시간이 초과되었습니다.'
}
try{
    $answer=Run-Cdp
    if($Probe){Write-Output $answer}else{Publish 'result' ([string]$answer)}
}catch{
    if($Probe){throw}else{Publish 'result' ('중단 · '+$_.Exception.Message)}
}finally{
    if($script:socket){
        if($script:runningToken){
            try{Evaluate ('(()=>{const s=window.__ssokCard;if(s&&s.token==='+($script:runningToken|ConvertTo-Json -Compress)+'){s.cancel=true;delete window.__ssokCard}return true})()')|Out-Null}catch{}
        }
        Close-Page
    }
}
