<#

.SYNOPSIS
    Intune Remediations detection script for expired computer certificates from one or more specific issuers.

.DESCRIPTION
    Searches the local computer's Personal certificate store (Cert:\LocalMachine\My) for expired certificates issued by any certification authority (CA) listed in $IssuerName. Exits 0 when none are found, and 1 when at least one is found, so that Intune runs the remediation script.

    List each issuing CA on its own line in $IssuerName. Enter the common name of the CA (for example, 'Contoso Issuing CA 1') or its full distinguished name exactly as shown in the certificate's Issuer property. The comparison is an exact match and is not case sensitive. The list must match the one in the remediation script.

    The script is intended to run as SYSTEM. It makes no changes to the certificate store.

    A transcript is written to C:\ProgramData\RMHCI\PowerShell. Transcripts from this script older than the number of days set in $LogRetentionDays are deleted on each run.

.INPUTS
    None.

.OUTPUTS
    A single line of text for the Intune detection output.

.EXAMPLE
    .\Detect-ExpiredComputerCertificate.ps1

    Run by Intune Remediations as SYSTEM in 64-bit PowerShell.

.LINK
    https://learn.microsoft.com/intune/intune-service/fundamentals/remediations

.NOTES
    Version:        1.1
    Creation Date:  December 24, 2026
    Last Updated:   December 24, 2026
    Author:         Richard Hicks
    Organization:   Richard M. Hicks Consulting, Inc.
    Contact:        rich@richardhicks.com
    Website:        https://www.richardhicks.com/

#>

[CmdletBinding()]

Param (

)

# Common name or full distinguished name of each issuing CA, one per line. Must match the remediation script.
$IssuerName = @(

    'REPLACE WITH ISSUING CA NAME'

)

# Transcripts from this script older than this many days are deleted
$LogRetentionDays = 30

$StorePath = 'Cert:\LocalMachine\My'
$ExitCode = 0

#Region Logging

# Intune renames scripts when it runs them, so the log name is set here. A logging failure does not stop the script.
$LogFolder = Join-Path -Path $env:ProgramData -ChildPath 'RMHCI\PowerShell'
$LogFile = Join-Path -Path $LogFolder -ChildPath "Detect-ExpiredComputerCertificate-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
$Logging = $false

Try {

    If (-not (Test-Path -Path $LogFolder)) {

        New-Item -Path $LogFolder -ItemType Directory -Force -ErrorAction Stop | Out-Null

    }

    Start-Transcript -Path $LogFile -ErrorAction Stop | Out-Null
    $Logging = $true

}

Catch {

    Write-Verbose "Unable to start transcript: $($_.Exception.Message)"

}

# Delete this script's old transcripts. Files that cannot be deleted, such as those owned by another user, are skipped.
$Cutoff = (Get-Date).AddDays(-$LogRetentionDays)

Get-ChildItem -Path $LogFolder -Filter 'Detect-ExpiredComputerCertificate-*.log' -File -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -lt $Cutoff -and $_.FullName -ne $LogFile } |
    Remove-Item -Force -ErrorAction SilentlyContinue

#EndRegion

Try {

    # Every entry must be filled in
    If (@($IssuerName).Count -eq 0 -or @($IssuerName | Where-Object { [string]::IsNullOrWhiteSpace($_) -or $_ -eq 'REPLACE WITH ISSUING CA NAME' }).Count -gt 0) {

        Throw 'IssuerName is not set, or has a blank or placeholder entry. Edit the script and enter the name of each issuing CA.'

    }

    $IssuerList = "'$($IssuerName -join "', '")'"

    #Region Find expired certificates

    $Now = Get-Date

    $Expired = @(Get-ChildItem -Path $StorePath -ErrorAction Stop | Where-Object {

        $_.NotAfter -lt $Now -and ($IssuerName -contains $_.Issuer -or $IssuerName -contains $_.GetNameInfo('SimpleName', $true))

    })

    #EndRegion

    If ($Expired.Count -eq 0) {

        Write-Output "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') Compliant: no expired certificates issued by $IssuerList."

    }

    Else {

        $Details = ($Expired | ForEach-Object { "$($_.Thumbprint) expired $($_.NotAfter.ToString('yyyy-MM-dd'))" }) -join '; '
        Write-Output "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') Not compliant: $($Expired.Count) expired certificate(s) issued by ${IssuerList}: $Details"
        $ExitCode = 1

    }

}

Catch {

    Write-Output "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') Detection failed: $($_.Exception.Message)"
    $ExitCode = 1

}

Finally {

    If ($Logging) {

        Stop-Transcript | Out-Null

    }

}

Exit $ExitCode
