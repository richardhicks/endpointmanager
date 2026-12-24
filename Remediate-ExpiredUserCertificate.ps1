<#

.SYNOPSIS
    Intune Remediations remediation script for expired user certificates from a specific issuer.

.DESCRIPTION
    Removes expired certificates issued by the certification authority set in $IssuerName from the current user's Personal certificate store (Cert:\CurrentUser\My). Exits 0 when all matching certificates are removed or none are found, and 1 when any removal fails.

    Set $IssuerName to the common name of the issuing CA (for example, 'Contoso Issuing CA 1') or to its full distinguished name exactly as shown in the certificate's Issuer property. The comparison is an exact match and is not case sensitive. The value must match the one in the detection script.

    Private keys are kept by default. Set $DeletePrivateKey to $true to delete them with the certificates. Do not do this if the issuer's certificates are used for S/MIME or EFS encryption, because data encrypted with a deleted key cannot be decrypted unless the key was archived or backed up.

    The script must run as the logged-on user. A transcript is written to C:\ProgramData\RMHCI\PowerShell. Transcripts from this script older than the number of days set in $LogRetentionDays are deleted on each run.

.INPUTS
    None.

.OUTPUTS
    A single line of text for the Intune remediation output.

.EXAMPLE
    .\Remediate-ExpiredUserCertificate.ps1

    Run by Intune Remediations with the logged-on user's credentials in 64-bit PowerShell.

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

# Common name or full distinguished name of the issuing CA. Must match the detection script.
$IssuerName = 'REPLACE WITH ISSUING CA NAME'

# Set to $true to permanently delete private keys along with the certificates
$DeletePrivateKey = $false

# Transcripts from this script older than this many days are deleted
$LogRetentionDays = 30

$StorePath = 'Cert:\CurrentUser\My'
$ExitCode = 0

#Region Logging

# Intune renames scripts when it runs them, so the log name is set here. A logging failure does not stop the script.
$LogFolder = Join-Path -Path $env:ProgramData -ChildPath 'RMHCI\PowerShell'
$LogFile = Join-Path -Path $LogFolder -ChildPath "Remediate-ExpiredUserCertificate-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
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

Get-ChildItem -Path $LogFolder -Filter 'Remediate-ExpiredUserCertificate-*.log' -File -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -lt $Cutoff -and $_.FullName -ne $LogFile } |
    Remove-Item -Force -ErrorAction SilentlyContinue

#EndRegion

Try {

    If ([string]::IsNullOrWhiteSpace($IssuerName) -or $IssuerName -eq 'REPLACE WITH ISSUING CA NAME') {

        Throw 'IssuerName is not set. Edit the script and enter the name of the issuing CA.'

    }

    # As SYSTEM, Cert:\CurrentUser is the SYSTEM account's store, not the user's
    If ([Security.Principal.WindowsIdentity]::GetCurrent().IsSystem) {

        Throw 'Running as SYSTEM. Set "Run this script using the logged-on credentials" to Yes in Intune.'

    }

    #Region Find expired certificates

    $Now = Get-Date

    $Expired = @(Get-ChildItem -Path $StorePath -ErrorAction Stop | Where-Object {

        $_.NotAfter -lt $Now -and ($_.Issuer -eq $IssuerName -or $_.GetNameInfo('SimpleName', $true) -eq $IssuerName)

    })

    #EndRegion

    #Region Remove expired certificates

    $Removed = @()
    $Failed = @()

    ForEach ($Certificate in $Expired) {

        # One failure does not prevent removal of the remaining certificates
        Try {

            Remove-Item -Path "$StorePath\$($Certificate.Thumbprint)" -DeleteKey:$DeletePrivateKey -ErrorAction Stop
            $Removed += $Certificate.Thumbprint

        }

        Catch {

            $Failed += "$($Certificate.Thumbprint) ($($_.Exception.Message))"

        }

    }

    #EndRegion

    $Message = "Removed $($Removed.Count) of $($Expired.Count) expired certificate(s) issued by '$IssuerName'."

    If ($Removed.Count -gt 0) {

        $Message += " Removed: $($Removed -join '; ')."

    }

    If ($Failed.Count -gt 0) {

        $Message += " Failed: $($Failed -join '; ')."
        $ExitCode = 1

    }

    Write-Output "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $Message"

}

Catch {

    Write-Output "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') Remediation failed: $($_.Exception.Message)"
    $ExitCode = 1

}

Finally {

    If ($Logging) {

        Stop-Transcript | Out-Null

    }

}

Exit $ExitCode
