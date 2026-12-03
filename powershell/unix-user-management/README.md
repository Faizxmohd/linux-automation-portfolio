Unix User Management Automation
Overview
A PowerShell-based automation solution designed to simplify Unix/Linux user management through Excel-based UID/GID tracking.

The script provides an interactive interface for user creation, UID allocation, user deletion, and archival while maintaining administrative logs.

This project demonstrates practical automation techniques used in Unix/Linux infrastructure administration.

Technologies Used
PowerShell
Unix/Linux
ImportExcel PowerShell Module
Microsoft Excel
UID/GID Management
Identity and Access Management (IAM)
Key Features
1. User Creation
Interactive user creation interface
Mirror-user lookup for GID identification
Automatic UID availability checks
Configurable UID search range
Duplicate username and UID validation
Unix-compatible passwd entry generation
Automated Excel tracker updates
2. User Deletion
Username-based record identification
Search across source and tracking workbooks
Archival of deleted user records
Automated Excel row deletion
Backup creation before modifications
3. Logging and Validation
Timestamped operational logs
File availability checks
Excel file-lock detection
Input validation
Error handling
Project Structure
unix-user-management/
│
├── unix_user_management.ps1
└── README.md
Prerequisites
Windows with PowerShell 5.1 or later
ImportExcel PowerShell module
Read/write permissions for the configured directories
Excel workbooks containing the required user information
Installation
Install the ImportExcel module:

Install-Module ImportExcel -Scope CurrentUser
Import the module:

Import-Module ImportExcel
Configuration
The script uses generic local paths:

$basePath = "C:\UnixUserManagement"

$uidSourcePath = "C:\UnixUserManagement\Data\Master_UNIX_UIDs.xlsx"

$targetFile = "C:\UnixUserManagement\Data\IDM_UserTracker.xlsx"
Create the required directories and place the source workbook in the Data directory.

The source workbook should contain a worksheet named Master UIDs with at least these columns:

UserName
UID
GID
The target tracker uses the following columns:

Date
UserName
Password
UID
GID
Home-Dir
Login-Shell
Passwd file entry
Usage
Run the script:

.\unix_user_management.ps1
The interactive menu provides three options:

=========================================
       Unix User Management Tool
=========================================

Select an option:

1. User Creation
2. User Deletion
3. Exit
User Creation Workflow
Select User Creation.
Enter an existing mirror username.
Retrieve the mirror user's GID.
Specify the UID search range.
Review available UIDs.
Select an available UID.
Enter the new username.
Enter the user's full name.
Generate the Unix passwd entry.
Update the Excel user tracker.
User Deletion Workflow
Select User Deletion.
Enter the username.
Search the source workbook.
Search the target workbook if required.
Archive the matching user record.
Remove the matching record from the workbook.
Record the operation in the log.
Example Generated Passwd Entry
exampleuser:x:10500:10500:Example User:/u001/users/exampleuser:/bin/bash
The example above is illustrative and does not represent an actual organizational account.

Logging
The script records activities such as:

User creation
User deletion
UID selection
Duplicate user detection
File access errors
Excel update failures
Logs are stored in:

C:\UnixUserManagement\Logs\UserManagement.log
Important Notes
This script manages Excel-based user records.
It does not directly create or delete Linux system accounts.
UID availability is checked against the configured workbooks, not against a live Linux or identity-management environment.
The x password field is a Unix passwd placeholder, not an actual password.
The script should be tested with sample data before use.
Workbook backups are created before modifications.
The deletion workflow may modify the source workbook.
The script is not designed for concurrent updates.
The script assumes the expected worksheet and column structure.
Security and Sanitization
This repository contains a sanitized version of an administrative automation workflow.

All organization-specific information has been removed, including:

Internal server names
Network share paths
Organizational file locations
User records
Sensitive infrastructure information
No production data or credentials are included.

Skills Demonstrated
PowerShell scripting
Unix/Linux administration
UID/GID allocation
Identity management automation
Excel data processing
Input validation
Error handling
Operational logging
Administrative workflow automation
Disclaimer
This project is intended for educational, demonstration, and portfolio purposes.

It should be reviewed, tested, and adapted before use in any production environment.
