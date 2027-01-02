importhks persist
importhks net

$script:pbapiKey = Get-Persist pbapikey

function pb_debug ($message, $messageColor, $meta)
{
    if (!$global:_debug_)
    { return 
    }
    if ($null -eq $messageColor)
    { $messageColor = "DarkYellow" 
    }
    Write-Host "    \\$message" -ForegroundColor $messageColor
    if ($null -ne $meta)
    {
        write-Host -NoNewline " $meta " -ForegroundColor Yellow
    }
}
function pb_debug_function ($function, $messageColor, $meta)
{
    if (!$global:_debug_)
    { return 
    }
    if ($null -eq $messageColor)
    { $messageColor = "Yellow" 
    }
    Write-Host ">_ $function" -ForegroundColor $messageColor
    if ($null -ne $meta)
    {
        write-Host -NoNewline " $meta " -ForegroundColor Yellow
    }
}
function pb_debug_return
{
    if (!$global:_debug_)
    { return 
    }
    Write-Host "#return# $($args -join " ")" -ForegroundColor Black -BackgroundColor DarkGray
    return
}

function Get-Devices ($apiKey)
{
    if($null -eq $apiKey)
    { 
        #$apiKey = Use-Scope Contacts Get-PersistentVariable pushBulletAPIKey 
        $pbapiKey = Get-Persist pbapikey
    }
    if($null -eq $pbapiKey)
    { Write-Host "No API Key" -ForegroundColor Red; return 
    }
    $res = https "GET /v2/devices" "api.pushbullet.com" "Access-Token: $pbapiKey"
    $jsonString = __match $res "{.+}" -g
    $json = (ConvertFrom-Json $jsonString)
    return $json.devices
}


function New-PushBulletPush
{
    param(
        [string]$message = "testing...",
        [string]$title = "Push from Clank",
        [string]$filePath
    )

    ___start New-PushBulletPush

    ___debug "initial:message:$message"
    ___debug "initial:title:$title"
    ___debug "initial:filePath:$filePath"

    $apiKey = __default $pbapiKey $(Get-Persist pbapikey)

    $headers = @{
        "Access-Token" = $apiKey
        "Content-Type" = "application/json"
    }

    ___debug "headers:$headers"

    $pushesUrl = "https://api.pushbullet.com/v2/pushes"

    if ([string]::IsNullOrWhiteSpace($filePath))
    {
        $payload = @{
            type  = "note"
            title = $title
            body  = $message
        }

        $data = $payload | ConvertTo-Json
        ___debug "body:$data"
        ___debug "url:$pushesUrl"

        $response = Invoke-RestMethod -Uri $pushesUrl -Method Post -Headers $headers -Body $data
    } else
    {
        if (-not (Test-Path -LiteralPath $filePath -PathType Leaf))
        {
            throw "File not found: $filePath"
        }

        $fileItem = Get-Item -LiteralPath $filePath
        $fileName = $fileItem.Name

        $mimeMap = @{
            ".txt"  = "text/plain"
            ".log"  = "text/plain"
            ".csv"  = "text/csv"
            ".json" = "application/json"
            ".xml"  = "application/xml"
            ".html" = "text/html"
            ".pdf"  = "application/pdf"
            ".zip"  = "application/zip"
            ".png"  = "image/png"
            ".jpg"  = "image/jpeg"
            ".jpeg" = "image/jpeg"
            ".gif"  = "image/gif"
            ".webp" = "image/webp"
            ".mp4"  = "video/mp4"
            ".mp3"  = "audio/mpeg"
        }
        $ext = $fileItem.Extension.ToLowerInvariant()
        $mimeType = if ($mimeMap.ContainsKey($ext))
        { $mimeMap[$ext] 
        } else
        { "application/octet-stream" 
        }

        # 1. Request upload URL & form fields
        $uploadReqBody = @{
            file_name = $fileName
            file_type = $mimeType
        } | ConvertTo-Json

        $uploadReqUrl = "https://api.pushbullet.com/v2/upload-request"
        ___debug "uploadReqUrl:$uploadReqUrl"
        $uploadReq = Invoke-RestMethod -Uri $uploadReqUrl -Method Post -Headers $headers -Body $uploadReqBody

        if ([string]::IsNullOrWhiteSpace($uploadReq.upload_url))
        {
            throw "Pushbullet did not return an upload_url."
        }

        # 2. Upload the file using HttpClient multipart/form-data
        Add-Type -AssemblyName System.Net.Http
        $httpClient = [System.Net.Http.HttpClient]::new()
        try
        {
            $multipart = [System.Net.Http.MultipartFormDataContent]::new()

            if ($uploadReq.data)
            {
                foreach ($prop in $uploadReq.data.PSObject.Properties)
                {
                    $stringContent = [System.Net.Http.StringContent]::new([string]$prop.Value)
                    $multipart.Add($stringContent, $prop.Name)
                }
            }

            $fileStream = [System.IO.File]::OpenRead($fileItem.FullName)
            try
            {
                $fileContent = [System.Net.Http.StreamContent]::new($fileStream)
                $fileContent.Headers.ContentType = [System.Net.Http.Headers.MediaTypeHeaderValue]::Parse($mimeType)
                $multipart.Add($fileContent, "file", $fileName)

                $uploadResponse = $httpClient.PostAsync($uploadReq.upload_url, $multipart).GetAwaiter().GetResult()
                $uploadResponse.EnsureSuccessStatusCode() | Out-Null
            } finally
            {
                $fileStream.Dispose()
                $multipart.Dispose()
            }
        } finally
        {
            $httpClient.Dispose()
        }

        # 3. Push the file reference
        $payload = @{
            type      = "file"
            title     = $title
            body      = $message
            file_name = $fileName
            file_type = $mimeType
            file_url  = $uploadReq.file_url
        }

        $data = $payload | ConvertTo-Json
        ___debug "body:$data"
        ___debug "url:$pushesUrl"

        $response = Invoke-RestMethod -Uri $pushesUrl -Method Post -Headers $headers -Body $data
    }

    ___debug "response:$response"
    ___end
} 

New-Alias -Name pbp -Value New-PushBulletPush -Scope Global -Force

function pb_log
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $variable,
        [Parameter()]
        [int]
        $columns = 1,
        [Parameter()]
        $ForegroundColor = 1
    )
    if ($variable -is [System.Array])
    {
        for ($i = 1; $i -le $variable.length; $i++)
        {
            [int]$width = 130 / $columns
            $item = "$($variable[$i - 1])"
            while ($item.Length -lt $width)
            {
                $item += " "
            }
            $item = $item.Substring(0, $width)
            if ($i % $columns -eq 0)
            {
                Write-Host $item -ForegroundColor $ForegroundColor
            } else
            {
                Write-Host -NoNewline $item -ForegroundColor $ForegroundColor
            }
        }
    }
}

