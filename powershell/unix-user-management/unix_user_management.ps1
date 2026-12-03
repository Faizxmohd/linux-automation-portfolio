# ============================================================
# Project: Unix User Management Automation
# Description:
# PowerShell automation for managing Unix/Linux user records,
# UID/GID allocation, user creation, deletion, and archival.
#
# Requirements:
# - PowerShell 5.1 or later
# - ImportExcel PowerShell module
#
# Note:
# This is a sanitized portfolio version.
# All organization-specific paths have been removed.
# ============================================================


# ============================================================
# INITIAL SETUP
# ============================================================

# Install the ImportExcel module if not already installed.
# Run this command separately during initial setup:
#
# Install-Module ImportExcel -Scope CurrentUser
#
# Load the ImportExcel module.

Import-Module ImportExcel -ErrorAction Stop


# ============================================================
# CONFIGURATION
# ============================================================

# Generic local directory for demonstration purposes.

$basePath = "C:\UnixUserManagement"

$logFile = Join-Path $basePath "Logs\UserManagement.log"

$uidSourcePath = Join-Path $basePath "Data\Master_UNIX_UIDs.xlsx"

$targetFile = Join-Path $basePath "Data\IDM_UserTracker.xlsx"

$worksheetName = "Master UIDs"

$deletedWorksheet = "DeletedUsers"


# Create log directory if it does not exist.

$logDir = Split-Path $logFile

if (-not (Test-Path $logDir)) {

    New-Item -Path $logDir -ItemType Directory -Force |
        Out-Null

}


# ============================================================
# LOGGING FUNCTION
# ============================================================

function Write-Log {

    param (
        [string]$Message,
        [string]$Level = "INFO"
    )

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    $entry = "$timestamp [$Level] $Message"

    Add-Content -Path $logFile -Value $entry

}


# ============================================================
# FILE LOCK CHECK
# ============================================================

function Test-FileLock {

    param (
        [string]$Path
    )

    if (-not (Test-Path $Path)) {
        return $false
    }

    try {

        $stream = [System.IO.File]::Open(
            $Path,
            'Open',
            'ReadWrite',
            'None'
        )

        $stream.Close()

        return $false

    }
    catch {

        return $true

    }

}


# ============================================================
# EXCEL DATA READING
# ============================================================

function Get-ExcelData {

    param (
        [string]$Path,
        [string]$Worksheet = "Master UIDs"
    )

    if (-not (Test-Path $Path)) {
        return @()
    }

    return @(
        Import-Excel `
            -Path $Path `
            -WorksheetName $Worksheet `
            -ErrorAction Stop
    )

}


# ============================================================
# UID VALIDATION
# ============================================================

function Test-ValidUID {

    param (
        [string]$UID
    )

    $parsedUID = 0

    return [int]::TryParse(
        $UID,
        [ref]$parsedUID
    ) -and $parsedUID -ge 0

}


# ============================================================
# INITIAL FILE VALIDATION
# ============================================================

if (-not (Test-Path $uidSourcePath)) {

    Write-Host "UID source file not found: $uidSourcePath"

    Write-Log "UID source file not found." -Level "ERROR"

    exit

}


try {

    $null = Get-ExcelData -Path $uidSourcePath

}
catch {

    Write-Host "Unable to read UID source file."

    Write-Log "Unable to read source file: $_" -Level "ERROR"

    exit

}


# Check whether source or target files are locked.

foreach ($file in @($uidSourcePath, $targetFile)) {

    if ((Test-Path $file) -and (Test-FileLock -Path $file)) {

        Write-Host "File is currently open: $file"

        Write-Host "Please close the file and rerun the script."

        Write-Log "File locked: $file" -Level "ERROR"

        exit

    }

}


# ============================================================
# USER DELETION AND ARCHIVAL FUNCTION
# ============================================================

function Remove-And-ArchiveUser {

    param (
        [string]$FilePath,
        [string]$Username,
        [string]$ArchivePath
    )

    if (-not (Test-Path $FilePath)) {

        Write-Log "File not found: $FilePath" -Level "ERROR"

        return $false

    }

    $excel = $null

    try {

        $sheetData = @(
            Get-ExcelData -Path $FilePath
        )

        $userToDelete = @(
            $sheetData | Where-Object {
                $_.UserName -eq $Username
            }
        )

        if ($userToDelete.Count -eq 0) {
            return $false
        }

        # Read existing archived users.

        $existingDeleted = @()

        if (Test-Path $ArchivePath) {

            try {

                $existingDeleted = @(
                    Import-Excel `
                        -Path $ArchivePath `
                        -WorksheetName $deletedWorksheet `
                        -ErrorAction Stop
                )

            }
            catch {

                # DeletedUsers worksheet may not exist yet.

                $existingDeleted = @()

            }

        }

        # Prepare archive records.

        $updatedDeleted = @($existingDeleted) + @($userToDelete)

        # Create a backup before modifying either workbook.

        $backupDir = Join-Path $basePath "Backups"

        New-Item -Path $backupDir `
            -ItemType Directory -Force | Out-Null

        $timestamp = Get-Date -Format "yyyyMMdd_HHmmss_fff"

        $sourceBackup = Join-Path $backupDir (
            "$(Split-Path $FilePath -Leaf).$timestamp.bak"
        )

        Copy-Item -Path $FilePath -Destination $sourceBackup

        if ($ArchivePath -ne $FilePath -and
            (Test-Path $ArchivePath)) {

            $archiveBackup = Join-Path $backupDir (
                "$(Split-Path $ArchivePath -Leaf).$timestamp.bak"
            )

            Copy-Item -Path $ArchivePath             -Destination $archiveBackup

        }

        # Archive user records before removing them.

        $updatedDeleted |
            Export-Excel `
                -Path $ArchivePath `
                -WorksheetName $deletedWorksheet `
                -ClearSheet `
                -AutoSize `
                -ErrorAction Stop

        Write-Log "User '$Username' archived successfully."

        # Open source workbook for row deletion.

        $excel = Open-ExcelPackage -Path $FilePath

        $sheet = $excel.Workbook.Worksheets[$worksheetName]

        if ($null -eq $sheet -or $null -eq $sheet.Dimension) {

            throw "Master UIDs worksheet is missing or empty."

        }

        # Identify the UserName column.

        $columns = @{}

        for (
            $col = 1;
            $col -le $sheet.Dimension.End.Column;
            $col++
        ) {

            $header = $sheet.Cells[1, $col].Text

            if ($header) {
                $columns[$header] = $col
            }

        }

        if (-not $columns.ContainsKey("UserName")) {

            throw "UserName column not found."

        }

        $usernameColIndex = $columns["UserName"]

        # Identify matching rows.

        $rowsToDelete = @()

        for (
            $row = 2;
            $row -le $sheet.Dimension.End.Row;
            $row++
        ) {

            if (
                $sheet.Cells[$row, $usernameColIndex].Text -eq
                $Username
            ) {

                $rowsToDelete += $row

            }

        }

        # Delete matching rows from bottom to top.

        foreach (
            $row in ($rowsToDelete | Sort-Object -Descending)
        ) {

            $sheet.DeleteRow($row)

            Write-Log "Deleted row $row for user '$Username'."

        }

        Close-ExcelPackage $excel

        $excel = $null

        Write-Host "User '$Username' deleted and archived."

        Write-Log "User '$Username' deleted successfully."

        return $true

    }
    catch {

        Write-Host "Error during user deletion: $_"

        Write-Log "Deletion error: $_" -Level "ERROR"

        Write-Host "Review the backup files before retrying."

        return $false

    }
    finally {

        if ($null -ne $excel) {
            $excel.Dispose()
        }

    }

}


# ============================================================
# MAIN MENU
# ============================================================

$continue = "Y"

do {

    Clear-Host

    Write-Host "=========================================" `
        -ForegroundColor Cyan

    Write-Host "       Unix User Management Tool" `
        -ForegroundColor Yellow

    Write-Host "=========================================" `
        -ForegroundColor Cyan

    Write-Host ""
    Write-Host "Select an option:"
    Write-Host "1. User Creation"
    Write-Host "2. User Deletion"
    Write-Host "3. Exit"
    Write-Host ""

    $choice = Read-Host "Enter your choice (1, 2 or 3)"


    switch ($choice) {


        # ====================================================
        # OPTION 1: USER CREATION
        # ====================================================

        "1" {

            Write-Log "User selected User Creation."

            $mirrorUsername = Read-Host `
                "Enter the mirror user's username"

            try {

                $uidData = @(
                    Get-ExcelData -Path $uidSourcePath
                )

                $targetData = @(
                    Get-ExcelData -Path $targetFile
                )

            }
            catch {

                Write-Host "Unable to read Excel data."

                Write-Log "Excel read error: $_" -Level "ERROR"

                break

            }

            # Search for the mirror user.

            $mirrorUserData = @(
                @($uidData) + @($targetData) |
                    Where-Object {
                        $_.UserName -eq $mirrorUsername
                    }
            )

            if ($mirrorUserData.Count -eq 0) {

                Write-Host "Mirror user not found."

                Write-Log "Mirror user not found: $mirrorUsername" `
                    -Level "WARNING"

                break

            }

            if ($mirrorUserData.Count -gt 1) {

                Write-Log "Multiple mirror user records found." `
                    -Level "WARNING"

            }

            $mirrorUser = $mirrorUserData |
                Select-Object -First 1

            $gid = 0

            if (-not :TryParse(
                [string]$mirrorUser.GID,
                [ref]$gid
            ) -or $gid -lt 0) {

                Write-Host "Mirror user has an invalid GID."

                break

            }

            Write-Host "Mirror user found with GID: $gid"


            # =================================================
            # UID RANGE SELECTION
            # =================================================

            $rangeInput = Read-Host `
                "Enter the range around the mirror GID"

            $range = 0

            if (-not :TryParse(
                $rangeInput,
                [ref]$range
            ) -or $range -lt 0) {

                Write-Host "Range must be a non-negative integer."

                Write-Log "Invalid UID range." -Level "ERROR"

                break

            }

            if ($range -gt 100) {

                Write-Host "Range cannot exceed 100."

                Write-Host "Setting range to 100."

                $range = 100

            }

            # Collect existing UIDs.

            $existingUIDs = @(
                @($uidData) + @($targetData) |
                    Where-Object {
                        Test-ValidUID -UID ([string]$_.UID)
                    } |
                    ForEach-Object {
                        [int]$_.UID
                    }
            )

            $existingUsernames = @(
                @($uidData) + @($targetData) |
                    ForEach-Object {
                        $_.UserName
                    }
            )

            $startUID = $gid

            $endUID = [long]$gid + $range

            if ($endUID -gt :MaxValue) {

                Write-Host "UID range exceeds supported integer values."

                break

            }

            $availableUIDs = @()

            for (
                $uid = [long]$startUID;
                $uid -le $endUID;
                $uid++
            ) {

                if ([int]$uid -notin $existingUIDs) {

                    $availableUIDs += [int]$uid

                }

            }

            if ($availableUIDs.Count -eq 0) {

                Write-Host "No available UIDs found."

                Write-Log "No available UIDs in selected range." `
                    -Level "WARNING"

                break

            }

            Write-Host ""
            Write-Host "Available UIDs:"
            Write-Host ($availableUIDs -join ", ")

            Write-Log "Available UIDs: $($availableUIDs -join ', ')"


            # =================================================
            # UID SELECTION
            # =================================================

            $selectedUIDInput = Read-Host `
                "Choose a UID (Press Enter for first available)"

            if (:IsNullOrWhiteSpace($selectedUIDInput)) {

                $selectedUID = $availableUIDs[0]

                Write-Host "Auto-selected UID: $selectedUID"

            }
            else {

                $selectedUID = 0

                if (-not :TryParse(
                    $selectedUIDInput,
                    [ref]$selectedUID
                )) {

                    Write-Host "Invalid UID entered."

                    break

                }

            }

            if ($selectedUID -notin $availableUIDs) {

                Write-Host "Selected UID is not available."

                Write-Log "Invalid UID selection: $selectedUID" `
                    -Level "ERROR"

                break

            }


            # =================================================
            # USERNAME VALIDATION
            # =================================================

            $username = (
                Read-Host "Enter the username"
            ).ToLower()

            if ($username -notmatch '^[a-z]+$') {

                Write-Host "Username must contain lowercase letters only."

                Write-Log "Invalid username: $username" `
                    -Level "ERROR"

                break

            }

            if ($username -in $existingUsernames) {

                Write-Host "Username '$username' already exists."

                Write-Log "Duplicate username: $username" `
                    -Level "ERROR"

                break

            }


            # =================================================
            # USER DETAILS
            # =================================================

            $fullname = Read-Host "Enter the user's full name"

            if (
                :IsNullOrWhiteSpace($fullname) -or
                $fullname -match '[:\r\n]'
            ) {

                Write-Host "Invalid full name."

                break

            }

            $password = "x"

            $homeDir = "/u001/users/$username"

            $loginShell = "/bin/bash"

            $passwdEntry = "${username}:${password}:${selectedUID}:${gid}:${fullname}:${homeDir}:${loginShell}"

            $date = Get-Date -Format "dd/MM/yyyy"


            # =================================================
            # CREATE USER RECORD
            # =================================================

            $userRow = [PSCustomObject]@{

                "Date"              = $date
                "UserName"          = $username
                "Password"          = $password
                "UID"               = $selectedUID
                "GID"               = $gid
                "Home-Dir"          = $homeDir
                "Login-Shell"       = $loginShell
                "Passwd file entry" = $passwdEntry

            }


            # =================================================
            # UPDATE EXCEL TRACKER
            # =================================================

            try {

                if (Test-FileLock -Path $targetFile) {

                    throw "Target workbook is currently locked."

                }

                if (Test-Path $targetFile) {

                    $existingData = @(
                        Get-ExcelData -Path $targetFile
                    )

                    $updatedData = @($existingData) + @($userRow)

                    $backupDir = Join-Path $basePath "Backups"

                    New-Item -Path $backupDir `
                        -ItemType Directory -Force | Out-Null

                    $backupName = "IDM_UserTracker_$(Get-Date -Format 'yyyyMMdd_HHmmss_fff').bak"

                    Copy-Item -Path $targetFile `
                        -Destination (Join-Path $backupDir $backupName)

                    $updatedData |
                        Export-Excel `
                            -Path $targetFile `
                            -WorksheetName $worksheetName `
                            -ClearSheet `
                            -AutoSize `
                            -ErrorAction Stop

                }
                else {

                    $dataDir = Split-Path $targetFile

                    if (-not (Test-Path $dataDir)) {

                        New-Item -Path $dataDir `
                            -ItemType Directory -Force |
                            Out-Null

                    }

                    $userRow |
                        Export-Excel `
                            -Path $targetFile `
                            -WorksheetName $worksheetName `
                            -AutoSize `
                            -ErrorAction Stop

                }

                Write-Host ""
                Write-Host "User created successfully."

                Write-Host "Username: $username"
                Write-Host "UID: $selectedUID"
                Write-Host "GID: $gid"

                Write-Host ""
                Write-Host "Generated passwd entry:"
                Write-Host $passwdEntry

                Write-Log "User '$username' created with UID $selectedUID and GID $gid."

            }
            catch {

                Write-Host "Error updating Excel tracker: $_"

                Write-Log "Excel update error: $_" `
                    -Level "ERROR"

            }

        }


        # ====================================================
        # OPTION 2: USER DELETION
        # ====================================================

        "2" {

            Write-Log "User selected User Deletion."

            $usernameToDelete = Read-Host `
                "Enter the username to delete"

            if (
                :IsNullOrWhiteSpace($usernameToDelete)
            ) {

                Write-Host "Username cannot be empty."

                break

            }

            $usernameToDelete = $usernameToDelete.ToLower()

            # Check file locks before modifying workbooks.

            $filesLocked = $false

            foreach ($file in @($uidSourcePath, $targetFile)) {

                if (
                    (Test-Path $file) -and
                    (Test-FileLock -Path $file)
                ) {

                    Write-Host "File is locked: $file"

                    $filesLocked = $true

                }

            }

            if ($filesLocked) {
                break
            }

            # Search source workbook first.

            $foundInSource = Remove-And-ArchiveUser `
                -FilePath $uidSourcePath `
                -Username $usernameToDelete `
                -ArchivePath $targetFile

            if (-not $foundInSource) {

                # Search target workbook.

                if (Test-Path $targetFile) {

                    $foundInTarget = Remove-And-ArchiveUser `
                        -FilePath $targetFile `
                        -Username $usernameToDelete `
                        -ArchivePath $targetFile

                    if (-not $foundInTarget) {

                        Write-Host "User not found or deletion failed."

                        Write-Log "Deletion unsuccessful for '$usernameToDelete'." `
                            -Level "WARNING"

                    }

                }
                else {

                    Write-Host "Target tracker does not exist."

                }

            }

        }


        # ====================================================
        # OPTION 3: EXIT
        # ====================================================

        "3" {

            Write-Log "User selected Exit."

            Write-Host "Exiting Unix User Management Tool."

            $continue = "N"

        }


        # ====================================================
        # INVALID SELECTION
        # ====================================================

        default {

            Write-Host "Invalid choice. Select 1, 2, or 3."

            Write-Log "Invalid menu selection: $choice" `
                -Level "WARNING"

        }

    }


    # ========================================================
    # CONTINUE PROMPT
    # ========================================================

    if ($choice -ne "3") {

        $continue = Read-Host `
            "Do you want to perform another operation? (Y/N)"

    }

}
while ($continue -eq "Y" -or $continue -eq "y")


# ============================================================
# END OF SCRIPT
# ============================================================
