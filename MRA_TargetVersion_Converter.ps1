# ECHONET lignt の MRA の json ファイルを特定バージョンのみに変更するスクリプト
# targetVersion には、 0x82 のプロパティの値をそのまま指定する。(例: 00005101  この場合は バージョン Q のリビジョン 1 を示す)

param (
    [Parameter(Mandatory)] [string]$inputFilePath,
    [Parameter(Mandatory)] [string]$checkVersion
)

#$inputfilePath = "D:\Temp\MRA_v1.3.1\devices\0x027D.json"
#$checkVersion = "00005101"

function Test-MRAVersion {
    # 有効範囲のバージョンの場合は $true, 無効な場合は $flase を返す
    param (
        [String] $fromVersion,
        [String] $toVersion,
        [UInt64] $targetVersion
    )
    
    $minVersion = [Convert]::ToUInt64([Char]$fromVersion)
    $maxVersion = ($toVersion -eq "latest") ? [UInt64]0xFF : [Convert]::ToUInt64([Char]$toVersion)

    if ( ( $targetVersion -ge $minVersion ) -and ($targetVersion -le $maxVersion) ) {
        return $true
    } else {
#Write-Host "from : $minVersion, to : $maxVersion, target: $targetVersion" 
        return $false
    }
}

# PowerShell のバージョンチェック
If ($PSVersionTable.PSVersion.Major -lt 7) {
    Write-Warning "PowerShell 7 以上が必要です : $($PSVersionTable.PSVersion)"
    exit 1
}

# 入力ファイルの存在確認
if (-Not (Test-Path $inputFilePath)) {
    Write-Error "指定されたJSONファイルが存在しません: $inputFilePath"
    exit 2
}

# 入力されたバージョン情報のチェック
if ( $checkVersion -match "^[0-9a-fA-F]{8}" ) {
    $targetVersion = ([convert]::ToUInt64($checkVersion, 16) -band 0x0000FF00) -shr 8 
    $targetRevision = [convert]::ToUInt64($checkVersion, 16) -band 0x000000FF
    # $revision は以降の処理では参照されない…
    Write-Host "対象機器の想定バージョンは $([Convert]::ToChar($targetVersion)) で、想定リビジョンは $targetRevision です"
} else {
    Write-Host "指定されたバージョン情報が想定されたフォーマットではありません (想定フォーマット 8桁の文字列で16進数表記): $checkVersion"
    exit 3
}

# json ファイルの読み込み
$jsonContent = Get-Content -Path $inputFilePath -Encoding utf8 | ConvertFrom-Json -AsHashtable

# json ファイル定義のチェック
if ( $null -ne $jsonContent.eoj ) {
    Write-Host "対象クラス : $($jsonContent.eoj)"
} else {
    Write-Host "対象クラスが定義が存在せず想定外フォーマットの json ファイルのため処理を中止します"
    exit 11
}

# json ファイル自身のバージョンチェック
if ( ! (Test-MRAVersion -fromVersion $jsonContent.validRelease.from -toVersion $jsonContent.validRelease.to -targetVersion $targetVersion)  ) {
    Write-Host "ファイル自身のバージョンが対象外のバージョンでした"
    exit 12
}

# 再定義用の HashTable を作成
$newContent = [ordered]@{}

foreach ( $key in $jsonContent.Keys ) {
    if ( ! ( $Key -eq "elProperties" ) ){
        #チェック対象外の要素なのでそのまま追加する
        $newContent[$Key] = $jsonContent[$Key]
    } else {
        #プロパティなのでチェックしながら要素を追加する

        # 要素追加用の配列を作成
        $newProperties = @()

        foreach ( $elProperty in $jsonContent["elProperties"]) {
            if ( Test-MRAVersion -fromVersion $elProperty.validRelease.from -toVersion $elProperty.validRelease.to -targetVersion $targetVersion ) {
                $newProperties += $elProperty
            } else {
                Write-Host "バージョン対象外のため定義を取り込みません。: $($elProperty.epc)`t$($elProperty.validRelease.from) ～ $($elProperty.validRelease.to)"
            }
        }
        $newContent[$Key] = $newProperties
    }
}

# 新しいファイルに出力(ファイル名は入力ファイル名の最後に拡張子として .new を追加)
$outputfilePath = $inputfilePath + ".new"
$newContent | ConvertTo-Json -Depth 20 | Out-File -Encoding utf8 -FilePath $outputfilePath -Force

Write-Host " $outputfilePath に新しい定義ファイルを出力しました"

exit 0
