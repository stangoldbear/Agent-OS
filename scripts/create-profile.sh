#!/bin/bash

# =============================================================================
# Agent OS - Create Profile Script
# =============================================================================
#
# PURPOSE:
#   Creates a new custom profile in your base Agent OS installation.
#   Profiles allow you to customize agent definitions, commands, and
#   standards for different tech stacks, frameworks, or project types.
#
# WHAT THIS SCRIPT DOES:
#   1. Validates the base Agent OS installation exists
#   2. Prompts for a profile name (or accepts via --name flag)
#   3. Creates the profile directory structure in ~/agent-os/profiles/
#   4. Optionally copies files from an existing profile as a starting point
#   5. Sets up profile inheritance from another profile
#   6. Creates a profile-config.yml with inheritance settings
#
# PROFILE INHERITANCE:
#   Profiles can inherit from other profiles, allowing you to:
#   - Override specific files (agents, commands, standards)
#   - Exclude inherited files you don't want
#   - Build specialized profiles on top of generic ones
#
#   Example inheritance chain:
#     default → rails → rails-api
#
#   The rails-api profile inherits everything from rails, which inherits
#   from default, but can override specific files or exclude others.
#
# USAGE:
#   # Interactive mode (prompts for all inputs)
#   ~/agent-os/scripts/create-profile.sh
#
#   # Specify profile name upfront
#   ~/agent-os/scripts/create-profile.sh --name my-profile
#
#   # Create profile with inheritance
#   ~/agent-os/scripts/create-profile.sh --name rails-api --inherit-from rails
#
#   # Create profile by copying existing one
#   ~/agent-os/scripts/create-profile.sh --name my-custom --copy-from default
#
# PROFILE STRUCTURE:
#   After creation, your profile will be located at:
#   ~/agent-os/profiles/<profile-name>/
#   ├── profile-config.yml         # Inheritance configuration
#   ├── agents/                    # Custom agent definitions
#   ├── commands/                  # Custom command definitions
#   ├── standards/                 # Custom coding standards
#   │   ├── global/
#   │   ├── frontend/
#   │   └── backend/
#   └── workflows/                 # Custom workflow definitions
#
# USING YOUR PROFILE:
#   Once created, install it in a project with:
#   ~/agent-os/scripts/project-install.sh --profile <profile-name>
#
# DEPENDENCIES:
#   - Base Agent OS installation at ~/agent-os
#   - common-functions.sh (automatically sourced)
#   - bash 4.0+
#
# EXIT CODES:
#   0 - Success
#   1 - Error (invalid name, profile exists, etc.)
#
# =============================================================================

# Exit immediately if any command fails
set -e

# Determine script location and key directory paths
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"  # Directory containing this script
BASE_DIR="$HOME/agent-os"                                        # Base Agent OS installation path
PROFILES_DIR="$BASE_DIR/profiles"                               # Profiles directory

# Load shared utility functions from the base installation
source "$SCRIPT_DIR/common-functions.sh"

# -----------------------------------------------------------------------------
# Default Values
# -----------------------------------------------------------------------------

PROFILE_NAME=""
INHERIT_FROM=""
COPY_FROM=""

# -----------------------------------------------------------------------------
# Validation Functions
# -----------------------------------------------------------------------------

validate_installation() {
    # Check base installation
    validate_base_installation

    if [[ ! -d "$PROFILES_DIR" ]]; then
        print_error "Profiles directory not found at $PROFILES_DIR"
        exit 1
    fi
}

# -----------------------------------------------------------------------------
# Profile Functions
# -----------------------------------------------------------------------------

get_available_profiles() {
    local profiles=()

    # Find all directories in profiles/
    for dir in "$PROFILES_DIR"/*; do
        if [[ -d "$dir" ]]; then
            profiles+=("$(basename "$dir")")
        fi
    done

    echo "${profiles[@]}"
}

# -----------------------------------------------------------------------------
# Profile Name Input
# -----------------------------------------------------------------------------

get_profile_name() {
    local valid=false

    while [[ "$valid" == "false" ]]; do
        echo ""
        echo ""
        echo ""
        print_status "Enter a name for the new profile:"
        echo "Example names: 'rails', 'python', 'react', 'wordpress'"
        echo ""

        read -p "$(echo -e "${BLUE}Profile name: ${NC}")" profile_input

        # Normalize the name
        PROFILE_NAME=$(normalize_name "$profile_input")

        if [[ -z "$PROFILE_NAME" ]]; then
            print_error "Profile name cannot be empty"
            continue
        fi

        # Check if profile already exists
        if [[ -d "$PROFILES_DIR/$PROFILE_NAME" ]]; then
            print_error "Profile '$PROFILE_NAME' already exists"
            echo "Please choose a different name"
            continue
        fi

        valid=true
        print_success "Profile name set to: $PROFILE_NAME"
    done
}

# -----------------------------------------------------------------------------
# Inheritance Selection
# -----------------------------------------------------------------------------

select_inheritance() {
    local profiles=($(get_available_profiles))

    if [[ ${#profiles[@]} -eq 0 ]]; then
        print_warning "No existing profiles found to inherit from"
        INHERIT_FROM=""
        return
    fi

    echo ""
    echo ""
    echo ""

    if [[ ${#profiles[@]} -eq 1 ]]; then
        # Only one profile exists
        print_status "Should this profile inherit from the '${profiles[0]}' profile?"
        echo ""
        read -p "$(echo -e "${BLUE}Inherit from '${profiles[0]}'? (y/n): ${NC}")" inherit_choice

        if [[ "$inherit_choice" == "y" ]] || [[ "$inherit_choice" == "Y" ]]; then
            INHERIT_FROM="${profiles[0]}"
            print_success "Profile will inherit from: $INHERIT_FROM"
        else
            INHERIT_FROM=""
            print_status "Profile will not inherit from any profile"
        fi
    else
        # Multiple profiles exist
        print_status "Select a profile to inherit from:"
        echo ""
        echo "  1) Don't inherit from any profile"

        local index=2
        for profile in "${profiles[@]}"; do
            echo "  $index) $profile"
            ((index++)) || true
        done

        echo ""
        read -p "$(echo -e "${BLUE}Enter selection (1-$((${#profiles[@]}+1))): ${NC}")" selection

        if [[ "$selection" == "1" ]]; then
            INHERIT_FROM=""
            print_status "Profile will not inherit from any profile"
        elif [[ "$selection" =~ ^[0-9]+$ ]] && [[ "$selection" -ge 2 ]] && [[ "$selection" -le $((${#profiles[@]}+1)) ]]; then
            INHERIT_FROM="${profiles[$((selection-2))]}"
            print_success "Profile will inherit from: $INHERIT_FROM"
        else
            print_error "Invalid selection"
            exit 1
        fi
    fi
}

# -----------------------------------------------------------------------------
# Copy Selection
# -----------------------------------------------------------------------------

select_copy_source() {
    # Only ask about copying if not inheriting
    if [[ -n "$INHERIT_FROM" ]]; then
        COPY_FROM=""
        return
    fi

    local profiles=($(get_available_profiles))

    if [[ ${#profiles[@]} -eq 0 ]]; then
        print_warning "No existing profiles found to copy from"
        COPY_FROM=""
        return
    fi

    echo ""
    echo ""
    echo ""

    if [[ ${#profiles[@]} -eq 1 ]]; then
        # Only one profile exists
        print_status "Do you want to copy the contents from the '${profiles[0]}' profile?"
        echo ""
        read -p "$(echo -e "${BLUE}Copy from '${profiles[0]}'? (y/n): ${NC}")" copy_choice

        if [[ "$copy_choice" == "y" ]] || [[ "$copy_choice" == "Y" ]]; then
            COPY_FROM="${profiles[0]}"
            print_success "Will copy contents from: $COPY_FROM"
        else
            COPY_FROM=""
            print_status "Will create empty profile structure"
        fi
    else
        # Multiple profiles exist
        print_status "Select a profile to copy from:"
        echo ""
        echo "  1) Don't copy from any profile"

        local index=2
        for profile in "${profiles[@]}"; do
            echo "  $index) $profile"
            ((index++)) || true
        done

        echo ""
        read -p "$(echo -e "${BLUE}Enter selection (1-$((${#profiles[@]}+1))): ${NC}")" selection

        if [[ "$selection" == "1" ]]; then
            COPY_FROM=""
            print_status "Will create empty profile structure"
        elif [[ "$selection" =~ ^[0-9]+$ ]] && [[ "$selection" -ge 2 ]] && [[ "$selection" -le $((${#profiles[@]}+1)) ]]; then
            COPY_FROM="${profiles[$((selection-2))]}"
            print_success "Will copy contents from: $COPY_FROM"
        else
            print_error "Invalid selection"
            exit 1
        fi
    fi
}

# -----------------------------------------------------------------------------
# Profile Creation
# -----------------------------------------------------------------------------

create_profile_structure() {
    local profile_path="$PROFILES_DIR/$PROFILE_NAME"

    print_status "Creating profile structure..."

    if [[ -n "$COPY_FROM" ]]; then
        # Copy from existing profile
        print_status "Copying from profile: $COPY_FROM"
        cp -r "$PROFILES_DIR/$COPY_FROM" "$profile_path"

        # Update profile-config.yml
        cat > "$profile_path/profile-config.yml" << EOF
inherits_from: false

# Profile configuration for $PROFILE_NAME
# Copied from: $COPY_FROM
EOF

        print_success "Profile copied and configured"

    else
        # Create new structure
        mkdir -p "$profile_path"

        # Create standard directories
        mkdir -p "$profile_path/standards/"
        mkdir -p "$profile_path/workflows/implementation"
        mkdir -p "$profile_path/workflows/planning"
        mkdir -p "$profile_path/workflows/specification"

        # Create profile-config.yml
        if [[ -n "$INHERIT_FROM" ]]; then
            cat > "$profile_path/profile-config.yml" << EOF
inherits_from: $INHERIT_FROM

# Uncomment and modify to exclude specific inherited files:
# exclude_inherited_files:
#   - standards/backend/api/*
#   - standards/backend/database/migrations.md
#   - workflows/implementation/specific-workflow.md
EOF
        else
            cat > "$profile_path/profile-config.yml" << EOF
inherits_from: false

# Profile configuration for $PROFILE_NAME
EOF
        fi

        print_success "Profile structure created"
    fi
}

# -----------------------------------------------------------------------------
# Main Execution
# -----------------------------------------------------------------------------

main() {
    clear
    echo ""
    echo -e "${BLUE}=== Agent OS - Create Profile Utility ===${NC}"
    echo ""

    # Validate installation
    validate_installation

    # Get profile name
    get_profile_name

    # Select inheritance
    select_inheritance

    # Select copy source (if not inheriting)
    select_copy_source

    # Create the profile
    create_profile_structure

    # Success message
    echo ""
    echo -e "${GREEN}════════════════════════════════════════════${NC}"
    echo ""
    print_success "Profile '$PROFILE_NAME' has been successfully created!"
    echo ""
    print_status "Location: $PROFILES_DIR/$PROFILE_NAME"

    if [[ -n "$INHERIT_FROM" ]]; then
        echo ""
        print_status "This profile inherits from: $INHERIT_FROM"
    elif [[ -n "$COPY_FROM" ]]; then
        echo ""
        print_status "This profile was copied from: $COPY_FROM"
    fi

    echo ""
    print_status "Next steps:"
    echo "  1. Customize standards, workflows, and configurations in your profile"
    echo "  2. Install Agent OS in a project using this profile with: ~/agent-os/scripts/project-install.sh --profile $PROFILE_NAME"
    echo ""
    echo -e "${GREEN}Visit the docs on customizing your profile: https://buildermethods.com/agent-os/profiles${NC}"
    echo ""
    echo -e "${GREEN}════════════════════════════════════════════${NC}"
    echo ""
}

# Run main function
main "$@"
