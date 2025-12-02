#!/bin/bash

# =============================================================================
# Agent OS - Base Installation Script
# =============================================================================
# This script installs Agent OS from the GitHub repository to ~/agent-os
# Handles both fresh installations and updates to existing installations
#
# Key features:
# - Downloads all repository files from GitHub
# - Manages existing installations with selective update options
# - Supports incremental updates (profiles only, scripts only, etc.)
# - Creates automatic backups before updates
# =============================================================================

# Exit immediately if a command exits with a non-zero status
set -e

# GitHub repository URL from which to download Agent OS
REPO_URL="https://github.com/buildermethods/agent-os"

# Installation paths
BASE_DIR="$HOME/agent-os"              # Main installation directory
TEMP_DIR=$(mktemp -d)                  # Temporary directory for downloads
COMMON_FUNCTIONS_TEMP="$TEMP_DIR/common-functions.sh"  # Temporary common functions file

# -----------------------------------------------------------------------------
# Bootstrap Functions (before common-functions.sh is available)
# -----------------------------------------------------------------------------
# These are minimal functions needed before we download and load the full
# common-functions.sh file. They provide basic output formatting during the
# initial download phase.
# -----------------------------------------------------------------------------

# ANSI color codes for terminal output formatting
BLUE='\033[0;36m'      # Cyan color for informational messages
RED='\033[0;31m'       # Red color for error messages
YELLOW='\033[1;33m'    # Yellow color for warnings and highlights
NC='\033[0m'           # No Color - resets to default terminal color

# Print an informational message in blue
# Usage: bootstrap_print "Your message here"
bootstrap_print() {
    echo -e "${BLUE}$1${NC}"
}

# Print an error message in red with an X symbol
# Usage: bootstrap_error "Error description"
bootstrap_error() {
    echo -e "${RED}✗ $1${NC}"
}

# Download the common-functions.sh file from GitHub
# This file contains shared utility functions used throughout the installation
# Returns: 0 on success, exits with 1 on failure
download_common_functions() {
    local functions_url="${REPO_URL}/raw/main/scripts/common-functions.sh"

    # Attempt to download the common functions file
    # -s: silent mode, -L: follow redirects, --fail: fail on HTTP errors
    if curl -sL --fail "$functions_url" -o "$COMMON_FUNCTIONS_TEMP"; then
        # Load the downloaded functions into the current shell environment
        source "$COMMON_FUNCTIONS_TEMP"
        return 0
    else
        bootstrap_error "Failed to download common-functions.sh"
        exit 1
    fi
}

# -----------------------------------------------------------------------------
# Initialize common functions
# -----------------------------------------------------------------------------
# Download and source the common functions file before proceeding
# -----------------------------------------------------------------------------

bootstrap_print "Initializing..."
download_common_functions

# Cleanup function to remove temporary files and restore terminal state
# This function is automatically called when the script exits (normal or error)
cleanup() {
    # Remove the temporary directory and all its contents
    if [[ -d "$TEMP_DIR" ]]; then
        rm -rf "$TEMP_DIR"
    fi
    # Restore the cursor visibility (in case it was hidden by spinner)
    # 2>/dev/null suppresses error messages, || true prevents script exit on error
    tput cnorm 2>/dev/null || true
}

# Register the cleanup function to run on script exit (EXIT signal)
# This ensures cleanup happens even if the script is interrupted or fails
trap cleanup EXIT

# -----------------------------------------------------------------------------
# Version Functions
# -----------------------------------------------------------------------------
# Functions for retrieving and comparing version information
# -----------------------------------------------------------------------------

# Retrieve the latest version number from the GitHub repository
# This downloads the config.yml file and extracts the version field
# Returns: Version string (e.g., "1.2.3")
get_latest_version() {
    local config_url="${REPO_URL}/raw/main/config.yml"
    # Download config.yml, find the version line, extract the version number,
    # and remove any carriage return/newline characters
    curl -sL "$config_url" | grep "^version:" | sed 's/version: *//' | tr -d '\r\n'
}

# -----------------------------------------------------------------------------
# Download Functions
# -----------------------------------------------------------------------------
# Functions for downloading files from the GitHub repository
# -----------------------------------------------------------------------------

# Download a single file from the GitHub repository
# Args:
#   $1 - relative_path: Path to the file in the repository (e.g., "scripts/install.sh")
#   $2 - dest_path: Absolute path where the file should be saved locally
# Returns: 0 on success, 1 on failure
download_file() {
    local relative_path=$1
    local dest_path=$2
    local file_url="${REPO_URL}/raw/main/${relative_path}"

    # Create the destination directory if it doesn't exist
    mkdir -p "$(dirname "$dest_path")"

    # Download the file using curl
    # -s: silent mode, -L: follow redirects, --fail: return error on HTTP error codes
    if curl -sL --fail "$file_url" -o "$dest_path"; then
        return 0
    else
        return 1
    fi
}

# Files and directories to exclude from installation
# These patterns prevent certain files from being downloaded during installation
EXCLUSIONS=(
    "scripts/base-install.sh"  # Exclude this script itself (already running)
    "old-versions/*"           # Exclude archived old versions
    ".git*"                    # Exclude git-related files (.git, .gitignore, etc.)
    ".github/*"                # Exclude GitHub-specific files (workflows, etc.)
)

# Check if a file path should be excluded from installation
# Args:
#   $1 - file_path: Path to check against exclusion patterns
# Returns: 0 if should be excluded, 1 if should be included
should_exclude() {
    local file_path=$1

    # Iterate through all exclusion patterns
    for pattern in "${EXCLUSIONS[@]}"; do
        # Check for exact match (no wildcards)
        if [[ "$file_path" == "$pattern" ]]; then
            return 0  # Exclude this file
        fi

        # Check wildcard patterns (e.g., "old-versions/*")
        if [[ "$pattern" == *"*"* ]]; then
            # Extract the prefix before the wildcard
            local prefix="${pattern%\*}"
            # Check if the file path starts with this prefix
            if [[ "$file_path" == "$prefix"* ]]; then
                return 0  # Exclude this file
            fi
        fi
    done

    return 1  # File is not excluded, should be included
}

# Retrieve all files from the GitHub repository using the GitHub API
# This function queries the GitHub tree API to get a complete list of all files
# in the repository, excluding files that match the EXCLUSIONS patterns
# Returns: List of file paths (one per line) or exits with error code 1
get_all_repo_files() {
    # The default branch of the repository to query
    local branch="main"

    # Extract the owner/repo portion from the full GitHub URL
    # Transforms: https://github.com/owner/repo -> owner/repo
    local repo_path=$(echo "$REPO_URL" | sed 's|^https://github.com/||')

    print_verbose "Repository path: $repo_path"

    # Construct the GitHub API URL for getting the repository tree
    # recursive=true ensures we get all files in all subdirectories
    local tree_url="https://api.github.com/repos/${repo_path}/git/trees/${branch}?recursive=true"

    print_verbose "Fetching from: $tree_url"

    # Download the repository tree data from GitHub API
    local response=$(curl -sL "$tree_url")

    # Validate that we received a response
    if [[ -z "$response" ]]; then
        print_verbose "Empty response from GitHub API"
        return 1
    fi

    # Show a preview of the response for debugging purposes
    print_verbose "Response preview: ${response:0:500}"

    # Check if the response contains an error message
    if echo "$response" | grep -q '"message"'; then
        # Extract and display the error message
        local error_msg=$(echo "$response" | grep -o '"message":"[^"]*"' | sed 's/"message":"//' | sed 's/"$//')
        print_verbose "GitHub API error: $error_msg"
        return 1
    fi

    # Verify that the response contains tree data
    # Use grep -c to count occurrences and avoid broken pipe errors
    if [[ $(echo "$response" | grep -c '"tree"' 2>/dev/null || true) -eq 0 ]]; then
        print_verbose "No tree data in response"
        return 1
    fi

    # Parse the JSON response to extract file paths
    # Try multiple parsers in order of preference: jq > python3 > awk

    if command -v jq &> /dev/null; then
        # jq is the preferred JSON parser (most reliable)
        print_verbose "Using jq to parse JSON"
        echo "$response" | jq -r '.tree[] | select(.type=="blob") | .path' | while read -r file_path; do
            # Only include files that are not in the exclusion list
            if ! should_exclude "$file_path"; then
                echo "$file_path"
            fi
        done

    elif command -v python3 &> /dev/null; then
        # Python is the second choice (very reliable, usually available)
        print_verbose "Using python to parse JSON"
        echo "$response" | python3 -c "
import sys, json
data = json.load(sys.stdin)
for item in data.get('tree', []):
    if item.get('type') == 'blob':
        print(item.get('path', ''))
" | while read -r file_path; do
            # Filter out empty paths and excluded files
            if [[ -n "$file_path" ]] && ! should_exclude "$file_path"; then
                echo "$file_path"
            fi
        done

    else
        # Fallback to awk parsing (least reliable but works without dependencies)
        print_verbose "Using sed/awk to parse JSON (less reliable)"
        # This uses awk to extract paths from JSON blob entries
        # Pattern: finds "type":"blob" followed by "path":"value"
        echo "$response" | awk -F'"' '/"type":"blob"/{blob=1} blob && /"path":/{print $4; blob=0}' | while read -r file_path; do
            if ! should_exclude "$file_path"; then
                echo "$file_path"
            fi
        done
    fi
}

# Download all files from the repository to the specified destination
# This orchestrates the download process by getting the file list and downloading each file
# Args:
#   $1 - dest_base: Base directory where files should be downloaded
# Returns: Echoes the number of successfully downloaded files
download_all_files() {
    local dest_base=$1
    local file_count=0

    print_verbose "Fetching repository file list..."

    # Get a list of all files from the repository (already filtered by exclusions)
    local all_files=$(get_all_repo_files)

    # Check if we got any files
    if [[ -z "$all_files" ]]; then
        echo "0"  # Return 0 to indicate no files downloaded
        return 1
    fi

    # Download each file from the list
    # Using <<< (here-string) instead of pipe to avoid subshell issues with variable scope
    while IFS= read -r file_path; do
        # Skip empty lines
        if [[ -n "$file_path" ]]; then
            # Construct the full destination path for this file
            local dest_file="${dest_base}/${file_path}"

            # Ensure the parent directory exists
            local dir_path=$(dirname "$dest_file")
            [[ -d "$dir_path" ]] || mkdir -p "$dir_path"

            # Attempt to download the file
            if download_file "$file_path" "$dest_file"; then
                # Increment counter (|| true prevents exit on arithmetic error in set -e mode)
                ((file_count++)) || true
                print_verbose "  Downloaded: ${file_path}"
            else
                print_verbose "  Failed to download: ${file_path}"
            fi
        fi
    done <<< "$all_files"

    # Output the total count (used by calling function)
    echo "$file_count"
}

# -----------------------------------------------------------------------------
# Helper Functions
# -----------------------------------------------------------------------------
# UI and visual feedback functions for the installation process
# -----------------------------------------------------------------------------

# Print a status message without a trailing newline
# Used when you want to append more text on the same line
# Args:
#   $1 - Message to print in blue
print_status_no_newline() {
    echo -ne "${BLUE}$1${NC}"
}

# Display an animated spinner for long-running operations
# This runs in an infinite loop and should be run as a background process
# Kill the process when the operation completes
spinner() {
    local delay=0.5  # Time between animation frames
    while true; do
        # Cycle through 4 animation states: no dots, 1 dot, 2 dots, 3 dots
        for dot_count in "" "." ".." "..."; do
            # \r returns to start of line, allowing us to overwrite the same line
            echo -ne "\r${BLUE}Installing Agent OS files${dot_count}${NC}   "
            sleep $delay
        done
    done
}

# -----------------------------------------------------------------------------
# Installation Functions
# -----------------------------------------------------------------------------
# Core functions for installing and updating Agent OS files
# -----------------------------------------------------------------------------

# Install all repository files to the base directory
# This is the main installation function that downloads all files
# Displays a spinner animation unless in verbose mode
# Returns: 0 on success, 1 on failure
install_all_files() {
    # Only show spinner if not in dry-run mode
    if [[ "$DRY_RUN" != "true" ]]; then
        spinner_pid=""

        # Show spinner unless verbose mode is enabled
        if [[ "$VERBOSE" != "true" ]]; then
            # Hide cursor to make spinner look cleaner
            tput civis 2>/dev/null || true
            # Start spinner in background process
            spinner &
            spinner_pid=$!  # Save process ID so we can kill it later
        else
            # In verbose mode, just show a status message
            print_status "Installing Agent OS files..."
        fi
    fi

    # Download all files from the repository
    local file_count
    file_count=$(download_all_files "$BASE_DIR")
    local download_status=$?

    # Stop the spinner if it's running
    if [[ -n "$spinner_pid" ]]; then
        kill $spinner_pid 2>/dev/null  # Send kill signal
        wait $spinner_pid 2>/dev/null  # Wait for process to terminate
        # Clear the current line and restore cursor visibility
        echo -ne "\r\033[K"             # \r moves to start, \033[K clears to end of line
        tput cnorm 2>/dev/null || true  # Show cursor again
    fi

    # Report results (unless in dry-run mode)
    if [[ "$DRY_RUN" != "true" ]]; then
        if [[ $download_status -eq 0 && $file_count -gt 0 ]]; then
            echo "✓ Installed $file_count files to ~/agent-os"
        else
            print_error "No files were downloaded"
            return 1
        fi
    fi

    # Make all shell scripts executable
    if [[ -d "$BASE_DIR/scripts" ]]; then
        chmod +x "$BASE_DIR/scripts/"*.sh 2>/dev/null || true
    fi

    return 0
}

# -----------------------------------------------------------------------------
# Overwrite Functions
# -----------------------------------------------------------------------------
# Functions for handling updates to existing installations
# Provides granular control over what gets updated
# -----------------------------------------------------------------------------

# Display an interactive menu for choosing how to handle an existing installation
# Shows current and latest versions, then presents 6 update options
# Args:
#   $1 - current_version: The currently installed version (may be empty)
#   $2 - latest_version: The latest available version from GitHub (may be empty)
prompt_overwrite_choice() {
    local current_version=$1
    local latest_version=$2

    echo ""
    echo -e "${YELLOW}=== ⚠️  Existing Installation Detected ===${NC}"
    echo ""

    echo "You already have a base installation of Agent OS"

    # Display current version if available
    if [[ -n "$current_version" ]]; then
        echo -e "  Your installed version: ${YELLOW}$current_version${NC}"
    else
        echo "  Your installed version: (unknown)"
    fi

    # Display latest available version if available
    if [[ -n "$latest_version" ]]; then
        echo -e "  Latest available version: ${YELLOW}$latest_version${NC}"
    else
        echo "  Latest available version: (unable to determine)"
    fi

    echo ""
    print_status "What would you like to do?"
    echo ""

    # -------------------------------------------------------------------------
    # Option 1: Full Update
    # Updates profiles, scripts, and CHANGELOG, plus version number in config
    # -------------------------------------------------------------------------
    echo -e "${YELLOW}1) Full update${NC}"
    echo ""
    echo "    Updates & overwrites:"
    echo "    - ~/agent-os/profiles/default/*"
    echo "    - ~/agent-os/scripts/*"
    echo "    - ~/agent-os/CHANGELOG.md"
    echo ""
    echo "    Updates your version number in ~/agent-os/config.yml but doesn't change anything else in this file."
    echo ""
    echo "    Everything else in your ~/agent-os folder will remain intact."
    echo ""

    # -------------------------------------------------------------------------
    # Option 2: Update Default Profile Only
    # Only updates the default profile, preserving everything else
    # -------------------------------------------------------------------------
    echo -e "${YELLOW}2) Update default profile only${NC}"
    echo ""
    echo "    Updates & overwrites:"
    echo "    - ~/agent-os/profiles/default/*"
    echo ""
    echo "    Everything else in your ~/agent-os folder will remain intact."
    echo ""

    # -------------------------------------------------------------------------
    # Option 3: Update Scripts Only
    # Only updates scripts, preserving everything else
    # -------------------------------------------------------------------------
    echo -e "${YELLOW}3) Update scripts only${NC}"
    echo ""
    echo "    Updates & overwrites:"
    echo "    - ~/agent-os/scripts/*"
    echo ""
    echo "    Everything else in your ~/agent-os folder will remain intact."
    echo ""

    # -------------------------------------------------------------------------
    # Option 4: Update config.yml Only
    # Completely replaces the config file with the latest version
    # -------------------------------------------------------------------------
    echo -e "${YELLOW}4) Update config.yml only${NC}"
    echo ""
    echo "    Updates & overwrites:"
    echo "    - ~/agent-os/config.yml"
    echo ""
    echo "    Everything else in your ~/agent-os folder will remain intact."
    echo ""

    # -------------------------------------------------------------------------
    # Option 5: Delete & Reinstall Fresh
    # Nuclear option - backs up current installation and does fresh install
    # -------------------------------------------------------------------------
    echo -e "${YELLOW}5) Delete & reinstall fresh${NC}"
    echo ""
    echo "    - Makes a backup of your current ~/agent-os folder at ~/agent-os.backup"
    echo "    - Deletes your current ~/agent-os folder and all of its contents."
    echo "    - Installs a fresh ~/agent-os base installation"
    echo ""

    # -------------------------------------------------------------------------
    # Option 6: Cancel
    # Exit the installation without making any changes
    # -------------------------------------------------------------------------
    echo -e "${YELLOW}6) Cancel and abort${NC}"
    echo ""

    # Read user's choice from the terminal
    # < /dev/tty forces reading from terminal even if stdin is redirected
    read -p "Enter your choice (1-6): " choice < /dev/tty

    # Execute the appropriate action based on user's choice
    case $choice in
        1)
            echo ""
            print_status "Performing full update..."
            full_update "$latest_version"
            ;;
        2)
            echo ""
            print_status "Updating default profile..."
            create_backup
            overwrite_profile
            ;;
        3)
            echo ""
            print_status "Updating scripts..."
            create_backup
            overwrite_scripts
            ;;
        4)
            echo ""
            print_status "Updating config.yml..."
            create_backup
            overwrite_config
            ;;
        5)
            echo ""
            print_status "Deleting & reinstalling fresh..."
            overwrite_all
            ;;
        6)
            echo ""
            print_warning "Installation cancelled"
            exit 0
            ;;
        *)
            # Invalid input - abort installation
            print_error "Invalid choice. Installation cancelled."
            exit 1
            ;;
    esac
}

# Create a backup copy of the existing installation
# This protects against data loss during updates by copying the entire
# installation directory to ~/agent-os.backup
# If a backup already exists, it is removed first
create_backup() {
    # Remove any existing backup directory
    if [[ -d "$BASE_DIR.backup" ]]; then
        rm -rf "$BASE_DIR.backup"
    fi

    # Copy the entire installation directory to the backup location
    # -R: recursive copy (includes all subdirectories and files)
    cp -R "$BASE_DIR" "$BASE_DIR.backup"

    echo "✓ Backed up existing installation to ~/agent-os.backup"
    echo ""
}

# Perform a full update of the installation
# This updates the default profile, scripts, CHANGELOG, and version number
# while preserving user customizations in config.yml and custom profiles
# Args:
#   $1 - latest_version: The version number to set in config.yml
full_update() {
    local latest_version=$1

    # Create backup before making any changes
    create_backup

    # -------------------------------------------------------------------------
    # Step 1: Update default profile
    # -------------------------------------------------------------------------
    print_status "Updating default profile..."
    # Remove the existing default profile directory
    rm -rf "$BASE_DIR/profiles/default"

    local file_count=0
    # Get all files from the repository that are in the profiles/default directory
    local all_files=$(get_all_repo_files | grep "^profiles/default/")

    if [[ -n "$all_files" ]]; then
        # Download each profile file
        while IFS= read -r file_path; do
            if [[ -n "$file_path" ]]; then
                local dest_file="${BASE_DIR}/${file_path}"
                local dir_path=$(dirname "$dest_file")
                # Create parent directory if it doesn't exist
                [[ -d "$dir_path" ]] || mkdir -p "$dir_path"

                if download_file "$file_path" "$dest_file"; then
                    ((file_count++)) || true
                    print_verbose "  Downloaded: ${file_path}"
                fi
            fi
        done <<< "$all_files"
    fi
    echo "✓ Updated default profile ($file_count files)"
    echo ""

    # -------------------------------------------------------------------------
    # Step 2: Update scripts
    # -------------------------------------------------------------------------
    print_status "Updating scripts..."
    # Remove the existing scripts directory
    rm -rf "$BASE_DIR/scripts"

    file_count=0
    # Get all files from the repository that are in the scripts directory
    all_files=$(get_all_repo_files | grep "^scripts/")

    if [[ -n "$all_files" ]]; then
        # Download each script file
        while IFS= read -r file_path; do
            if [[ -n "$file_path" ]]; then
                local dest_file="${BASE_DIR}/${file_path}"
                local dir_path=$(dirname "$dest_file")
                [[ -d "$dir_path" ]] || mkdir -p "$dir_path"

                if download_file "$file_path" "$dest_file"; then
                    ((file_count++)) || true
                    print_verbose "  Downloaded: ${file_path}"
                fi
            fi
        done <<< "$all_files"

        # Make all downloaded scripts executable
        chmod +x "$BASE_DIR/scripts/"*.sh 2>/dev/null || true
    fi
    echo "✓ Updated scripts ($file_count files)"
    echo ""

    # -------------------------------------------------------------------------
    # Step 3: Update CHANGELOG.md
    # -------------------------------------------------------------------------
    print_status "Updating CHANGELOG.md..."
    if download_file "CHANGELOG.md" "$BASE_DIR/CHANGELOG.md"; then
        echo "✓ Updated CHANGELOG.md"
    fi
    echo ""

    # -------------------------------------------------------------------------
    # Step 4: Update version number in config.yml
    # -------------------------------------------------------------------------
    # This surgically updates only the version line, preserving all other
    # user customizations in config.yml
    print_status "Updating version number in config.yml..."
    if [[ -f "$BASE_DIR/config.yml" ]] && [[ -n "$latest_version" ]]; then
        # Use sed to replace only the version line
        # -i.bak creates a backup, then we delete it
        sed -i.bak "s/^version:.*/version: $latest_version/" "$BASE_DIR/config.yml"
        rm -f "$BASE_DIR/config.yml.bak"
        echo "✓ Updated version to $latest_version in config.yml"
    fi
    echo ""

    print_success "Full update completed!"
}

# Delete everything and perform a completely fresh installation
# This is the "nuclear option" - moves the current installation to backup
# and installs a clean copy from GitHub
overwrite_all() {
    # Remove any existing backup directory
    if [[ -d "$BASE_DIR.backup" ]]; then
        rm -rf "$BASE_DIR.backup"
    fi

    # Move (not copy) the current installation to the backup location
    # This is faster than copying and ensures the original is fully removed
    mv "$BASE_DIR" "$BASE_DIR.backup"
    echo "✓ Backed up existing installation to ~/agent-os.backup"
    echo ""

    # Perform a completely fresh installation
    perform_fresh_installation
}

# Update only the default profile
# Removes the existing default profile and downloads a fresh copy from GitHub
# All other files (scripts, config, custom profiles) remain unchanged
overwrite_profile() {
    # Remove the existing default profile directory
    rm -rf "$BASE_DIR/profiles/default"

    local file_count=0

    # Get all repository files that are in the profiles/default directory
    local all_files=$(get_all_repo_files | grep "^profiles/default/")

    if [[ -n "$all_files" ]]; then
        # Download each profile file
        while IFS= read -r file_path; do
            if [[ -n "$file_path" ]]; then
                local dest_file="${BASE_DIR}/${file_path}"
                local dir_path=$(dirname "$dest_file")
                # Create parent directory if needed
                [[ -d "$dir_path" ]] || mkdir -p "$dir_path"

                if download_file "$file_path" "$dest_file"; then
                    ((file_count++)) || true
                    print_verbose "  Downloaded: ${file_path}"
                fi
            fi
        done <<< "$all_files"
    fi

    echo "✓ Updated default profile ($file_count files)"
    echo ""
    print_success "Default profile has been updated!"
}

# Update only the scripts directory
# Removes all existing scripts and downloads fresh copies from GitHub
# All other files (profiles, config) remain unchanged
overwrite_scripts() {
    # Remove the existing scripts directory
    rm -rf "$BASE_DIR/scripts"

    local file_count=0

    # Get all repository files that are in the scripts directory
    local all_files=$(get_all_repo_files | grep "^scripts/")

    if [[ -n "$all_files" ]]; then
        # Download each script file
        while IFS= read -r file_path; do
            if [[ -n "$file_path" ]]; then
                local dest_file="${BASE_DIR}/${file_path}"
                local dir_path=$(dirname "$dest_file")
                [[ -d "$dir_path" ]] || mkdir -p "$dir_path"

                if download_file "$file_path" "$dest_file"; then
                    ((file_count++)) || true
                    print_verbose "  Downloaded: ${file_path}"
                fi
            fi
        done <<< "$all_files"

        # Make all downloaded scripts executable
        chmod +x "$BASE_DIR/scripts/"*.sh 2>/dev/null || true
    fi

    echo "✓ Updated scripts ($file_count files)"
    echo ""
    print_success "Scripts have been updated!"
}

# Update only the config.yml file
# Downloads a fresh copy of config.yml from GitHub
# WARNING: This will overwrite ALL user customizations in config.yml
# All other files remain unchanged
overwrite_config() {
    # Download the latest config.yml from GitHub
    if download_file "config.yml" "$BASE_DIR/config.yml"; then
        print_verbose "  Downloaded: config.yml"
    fi

    echo "✓ Updated config.yml"
    echo ""
    print_success "Config has been updated!"
}

# -----------------------------------------------------------------------------
# Main Installation Functions
# -----------------------------------------------------------------------------
# High-level functions that orchestrate the installation process
# -----------------------------------------------------------------------------

# Perform a fresh installation of Agent OS
# This is called either for a first-time installation or after choosing
# the "delete & reinstall" option
# Displays configuration, creates directories, downloads files, and shows next steps
perform_fresh_installation() {
    echo ""
    print_status "Configuration:"
    echo -e "  Repository: ${YELLOW}${REPO_URL}${NC}"
    echo -e "  Target: ${YELLOW}~/agent-os${NC}"
    echo ""

    # Create the base installation directory
    # ensure_dir is a function from common-functions.sh
    ensure_dir "$BASE_DIR"
    echo "✓ Created base directory: ~/agent-os"
    echo ""

    # Download and install all files from the repository
    if ! install_all_files; then
        print_error "Installation failed"
        exit 1
    fi

    # -------------------------------------------------------------------------
    # Display success message and next steps
    # -------------------------------------------------------------------------
    echo ""
    print_success "Agent OS has been successfully installed!"
    echo ""
    echo -e "${GREEN}Next steps:${NC}"
    echo ""
    echo -e "${GREEN}1) Customize your profile's standards in ~/agent-os/profiles/default/standards${NC}"
    echo ""
    echo -e "${GREEN}2) Navigate to a project directory${NC}"
    echo -e "   ${YELLOW}cd path/to/project-directory${NC}"
    echo ""
    echo -e "${GREEN}3) Install Agent OS in your project by running:${NC}"
    echo -e "   ${YELLOW}~/agent-os/scripts/project-install.sh${NC}"
    echo ""
    echo -e "${GREEN}Visit the docs for guides on how to use Agent OS: https://buildermethods.com/agent-os${NC}"
    echo ""
}

# Check if Agent OS is already installed and handle accordingly
# If installed: shows update menu with version comparison
# If not installed: performs fresh installation
check_existing_installation() {
    if [[ -d "$BASE_DIR" ]]; then
        # Installation directory exists - this is an update scenario

        # Try to get the current installed version from config.yml
        local current_version=""
        if [[ -f "$BASE_DIR/config.yml" ]]; then
            # get_yaml_value is a function from common-functions.sh
            current_version=$(get_yaml_value "$BASE_DIR/config.yml" "version" "")
        fi

        # Get the latest available version from GitHub
        local latest_version=$(get_latest_version)

        # Show the interactive update menu
        prompt_overwrite_choice "$current_version" "$latest_version"
    else
        # No existing installation - perform fresh install
        perform_fresh_installation
    fi
}

# -----------------------------------------------------------------------------
# Global Variables
# -----------------------------------------------------------------------------
# Configuration flags that control script behavior
# These can be modified by command-line arguments
# -----------------------------------------------------------------------------

VERBOSE=false  # When true, shows detailed output during operations
DRY_RUN=false  # When true, simulates operations without making changes (not currently used)

# -----------------------------------------------------------------------------
# Main Execution
# -----------------------------------------------------------------------------
# Entry point of the script - parses arguments and starts installation
# -----------------------------------------------------------------------------

# Main function that orchestrates the entire installation process
# Handles command-line argument parsing, dependency checking, and installation
# Args: Command-line arguments passed to the script ($@)
main() {
    # Display the installation header
    # print_section is a function from common-functions.sh
    print_section "Agent OS Base Installation"

    # -------------------------------------------------------------------------
    # Parse command-line arguments
    # -------------------------------------------------------------------------
    while [[ $# -gt 0 ]]; do
        case $1 in
            -v|--verbose)
                # Enable verbose mode for detailed output
                VERBOSE=true
                shift  # Move to next argument
                ;;
            -h|--help)
                # Display help message and exit
                echo "Usage: $0 [OPTIONS]"
                echo ""
                echo "Options:"
                echo "  -v, --verbose    Show verbose output"
                echo "  -h, --help       Show this help message"
                exit 0
                ;;
            *)
                # Unknown argument - show error and exit
                print_error "Unknown option: $1"
                echo "Use -h or --help for usage information"
                exit 1
                ;;
        esac
    done

    # -------------------------------------------------------------------------
    # Dependency check
    # -------------------------------------------------------------------------
    # Verify that curl is installed (required for downloading files)
    if ! command -v curl &> /dev/null; then
        print_error "curl is required but not installed. Please install curl and try again."
        exit 1
    fi

    # -------------------------------------------------------------------------
    # Start installation
    # -------------------------------------------------------------------------
    # This will either perform a fresh install or show the update menu
    # depending on whether Agent OS is already installed
    check_existing_installation
}

# =============================================================================
# Script execution starts here
# =============================================================================
# Call the main function and pass all command-line arguments to it
# "$@" preserves each argument as a separate quoted string
main "$@"
