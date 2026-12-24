<#

.SYNOPSIS
    Intune Remediations detection script for expired user certificates from one or more issuers.

.DESCRIPTION
    Searches the current user's Personal certificate store (Cert:\CurrentUser\My) for expired certificates issued by any of the certification authorities listed in $IssuerName. Exits 0 when none are found, and 1 when at least one is found, so that Intune runs the remediation script.

    Add one entry to $IssuerName for each issuing CA. Each entry is the CA's common name (for example, 'Contoso Issuing CA 1') or its full distinguished name exactly as shown in the certificate's Issuer property. The comparison is an exact match and is not case sensitive. The list must match the one in the remediation script.

    The script must run as the logged-on user. It makes no changes to the certificate store.

    A transcript is written to C:\ProgramData\RMHCI\PowerShell. Transcripts from this script older than the number of days set in $LogRetentionDays are deleted on each run.

.INPUTS
    None.

.OUTPUTS
    A single line of text for the Intune detection output.

.EXAMPLE
    .\Detect-ExpiredUserCertificate.ps1

    Run by Intune Remediations with the logged-on user's credentials in 64-bit PowerShell.

.LINK
    https://learn.microsoft.com/intune/intune-service/fundamentals/remediations

.NOTES
    Version:        1.2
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

# Common names or full distinguished names of the issuing CAs, one per line. Must match the remediation script.
$IssuerName = @(

    'REPLACE WITH ISSUING CA NAME'

)

# Transcripts from this script older than this many days are deleted
$LogRetentionDays = 30

$StorePath = 'Cert:\CurrentUser\My'
$ExitCode = 0

#Region Logging

# Intune renames scripts when it runs them, so the log name is set here. A logging failure does not stop the script.
$LogFolder = Join-Path -Path $env:ProgramData -ChildPath 'RMHCI\PowerShell'
$LogFile = Join-Path -Path $LogFolder -ChildPath "Detect-ExpiredUserCertificate-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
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

Get-ChildItem -Path $LogFolder -Filter 'Detect-ExpiredUserCertificate-*.log' -File -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -lt $Cutoff -and $_.FullName -ne $LogFile } |
    Remove-Item -Force -ErrorAction SilentlyContinue

#EndRegion

Try {

    $BlankIssuer = @($IssuerName | Where-Object { [string]::IsNullOrWhiteSpace($_) })

    If (@($IssuerName).Count -eq 0 -or $BlankIssuer.Count -gt 0 -or $IssuerName -contains 'REPLACE WITH ISSUING CA NAME') {

        Throw 'IssuerName is not set, or has a blank or placeholder entry. Edit the script and enter the name of each issuing CA.'

    }

    $IssuerList = "'$($IssuerName -join "', '")'"

    # As SYSTEM, Cert:\CurrentUser is the SYSTEM account's store, which would report a false result
    If ([Security.Principal.WindowsIdentity]::GetCurrent().IsSystem) {

        Throw 'Running as SYSTEM. Set "Run this script using the logged-on credentials" to Yes in Intune.'

    }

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

        $Details = ($Expired | ForEach-Object { "$($_.Thumbprint) from '$($_.GetNameInfo('SimpleName', $true))' expired $($_.NotAfter.ToString('yyyy-MM-dd'))" }) -join '; '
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
