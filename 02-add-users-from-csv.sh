#!/bin/bash
set -euo pipefail

#=============================================================================
# CONFIGURATION
#=============================================================================
# Default CSV file location
CSV_FILE="${1:-users.csv}"

# Default shell for all users
DEFAULT_SHELL="/bin/bash"

# Home directory mappings by group
# Format: "group:home_base_path"
declare -A HOME_DIR_MAP=(
    ["students"]="/home"
    ["postgrads"]="/home"
    ["lecturers"]="/home2"
    ["account-ops"]="/home2"
    ["admins"]="/home2"
)

# Default home directory if group not found in map
DEFAULT_HOME_BASE="/home"

#=============================================================================
# FUNCTIONS
#=============================================================================
get_home_base() {
    local group="$1"
    echo "${HOME_DIR_MAP[$group]:-$DEFAULT_HOME_BASE}"
}

#=============================================================================
# SCRIPT START
#=============================================================================
echo "=========================================="
echo "FreeIPA: Bulk User Creation from CSV"
echo "=========================================="

# Validate CSV file exists
if [[ ! -f "$CSV_FILE" ]]; then
    echo "ERROR: CSV file '$CSV_FILE' not found"
    echo ""
    echo "Usage: $0 [path/to/users.csv]"
    echo ""
    echo "CSV Format: username,first,last,email,password,group"
    exit 1
fi

echo "Reading users from: $CSV_FILE"
echo ""

# Skip header line and process CSV
LINE_NUM=0
SUCCESS_COUNT=0
SKIP_COUNT=0
ERROR_COUNT=0

while IFS=, read -r username firstname lastname email password group; do
    LINE_NUM=$((LINE_NUM + 1))

    # Skip header
    if [[ $LINE_NUM -eq 1 ]]; then
        continue
    fi

    # Trim whitespace
    username=$(echo "$username" | xargs)
    firstname=$(echo "$firstname" | xargs)
    lastname=$(echo "$lastname" | xargs)
    email=$(echo "$email" | xargs)
    password=$(echo "$password" | xargs)
    group=$(echo "$group" | xargs)

    # Skip empty lines
    if [[ -z "$username" ]]; then
        continue
    fi

    echo "Processing: $username ($firstname $lastname) → group: $group"

    # Validate required fields
    if [[ -z "$firstname" || -z "$lastname" || -z "$email" || -z "$password" || -z "$group" ]]; then
        echo "  ✗ ERROR: Missing required fields on line $LINE_NUM"
        ERROR_COUNT=$((ERROR_COUNT + 1))
        echo ""
        continue
    fi

    # Determine home directory
    HOME_BASE=$(get_home_base "$group")
    HOME_DIR="$HOME_BASE/$username"

    # Create user (idempotent - will skip if exists)
    if ipa user-show "$username" &>/dev/null; then
        echo "  → User $username already exists, skipping creation"
        SKIP_COUNT=$((SKIP_COUNT + 1))
    else
        if ipa user-add "$username" \
            --first="$firstname" \
            --last="$lastname" \
            --email="$email" \
            --homedir="$HOME_DIR" \
            --shell="$DEFAULT_SHELL" \
            --gecos="$firstname $lastname" 2>/dev/null; then

            echo "  ✓ Created user: $username"

            # Set password from CSV
            if echo "$password" | ipa passwd "$username" --password 2>/dev/null; then
                echo "  ✓ Set password for $username"
            else
                echo "  ✗ Failed to set password for $username"
                ERROR_COUNT=$((ERROR_COUNT + 1))
            fi

            SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
        else
            echo "  ✗ Failed to create user: $username"
            ERROR_COUNT=$((ERROR_COUNT + 1))
            echo ""
            continue
        fi
    fi

    # Add user to group (idempotent)
    if ipa group-show "$group" &>/dev/null; then
        if ipa group-add-member "$group" --users="$username" 2>/dev/null; then
            echo "  ✓ Added to group: $group"
        else
            echo "  → Already member of group: $group"
        fi
    else
        echo "  ✗ WARNING: Group '$group' does not exist!"
        ERROR_COUNT=$((ERROR_COUNT + 1))
    fi

    echo ""

done < "$CSV_FILE"

echo "=========================================="
echo "Summary:"
echo "  Created:  $SUCCESS_COUNT users"
echo "  Skipped:  $SKIP_COUNT users (already exist)"
echo "  Errors:   $ERROR_COUNT"
echo "=========================================="

if [[ $ERROR_COUNT -gt 0 ]]; then
    exit 1
fi
