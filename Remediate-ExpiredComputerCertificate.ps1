<#

.SYNOPSIS
    Intune Remediations remediation script for expired computer certificates from one or more specific issuers.

.DESCRIPTION
    Removes expired certificates issued by any certification authority (CA) listed in $IssuerName from the local computer's Personal certificate store (Cert:\LocalMachine\My). Exits 0 when all matching certificates are removed or none are found, and 1 when any removal fails.

    List each issuing CA on its own line in $IssuerName. Enter the common name of the CA (for example, 'Contoso Issuing CA 1') or its full distinguished name exactly as shown in the certificate's Issuer property. The comparison is an exact match and is not case sensitive. The list must match the one in the detection script.

    Private keys are kept by default. Set $DeletePrivateKey to $true to delete them with the certificates. Do not do this if certificates are renewed with the same key, because deleting the key also breaks the renewed certificate, or if the keys are needed to decrypt existing data.

    The script must run as SYSTEM or as an elevated administrator. A transcript is written to C:\ProgramData\RMHCI\PowerShell. Transcripts from this script older than the number of days set in $LogRetentionDays are deleted on each run.

.INPUTS
    None.

.OUTPUTS
    A single line of text for the Intune remediation output.

.EXAMPLE
    .\Remediate-ExpiredComputerCertificate.ps1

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

# Common name or full distinguished name of each issuing CA, one per line. Must match the detection script.
$IssuerName = @(

    'REPLACE WITH ISSUING CA NAME'

)

# Set to $true to permanently delete private keys along with the certificates
$DeletePrivateKey = $false

# Transcripts from this script older than this many days are deleted
$LogRetentionDays = 30

$StorePath = 'Cert:\LocalMachine\My'
$ExitCode = 0

#Region Logging

# Intune renames scripts when it runs them, so the log name is set here. A logging failure does not stop the script.
$LogFolder = Join-Path -Path $env:ProgramData -ChildPath 'RMHCI\PowerShell'
$LogFile = Join-Path -Path $LogFolder -ChildPath "Remediate-ExpiredComputerCertificate-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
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

Get-ChildItem -Path $LogFolder -Filter 'Remediate-ExpiredComputerCertificate-*.log' -File -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -lt $Cutoff -and $_.FullName -ne $LogFile } |
    Remove-Item -Force -ErrorAction SilentlyContinue

#EndRegion

Try {

    # Every entry must be filled in
    If (@($IssuerName).Count -eq 0 -or @($IssuerName | Where-Object { [string]::IsNullOrWhiteSpace($_) -or $_ -eq 'REPLACE WITH ISSUING CA NAME' }).Count -gt 0) {

        Throw 'IssuerName is not set, or has a blank or placeholder entry. Edit the script and enter the name of each issuing CA.'

    }

    $IssuerList = "'$($IssuerName -join "', '")'"

    # Removing certificates from the computer store requires administrative rights
    If (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {

        Throw 'Administrative rights are required. Set "Run this script using the logged-on credentials" to No in Intune.'

    }

    #Region Find expired certificates

    $Now = Get-Date

    $Expired = @(Get-ChildItem -Path $StorePath -ErrorAction Stop | Where-Object {

        $_.NotAfter -lt $Now -and ($IssuerName -contains $_.Issuer -or $IssuerName -contains $_.GetNameInfo('SimpleName', $true))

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

    $Message = "Removed $($Removed.Count) of $($Expired.Count) expired certificate(s) issued by $IssuerList."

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
