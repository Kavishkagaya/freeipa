#!/bin/bash
set -euo pipefail

#=============================================================================
# CONFIGURATION
#=============================================================================
USER_GROUPS=("students" "postgrads" "lecturers" "account-ops")
BUILTIN_ADMIN_GROUP="admins"
CUSTOM_PRIVILEGE_NAME="Account Operations Privilege"
CUSTOM_ROLE_NAME="Account Operator"

#=============================================================================
# SCRIPT START
#=============================================================================
echo "========================================"
echo "FreeIPA: Creating Groups and Privileges"
echo "========================================"

# Create user groups
echo "Creating user groups..."
for GROUP in "${USER_GROUPS[@]}"; do
    if ipa group-show "$GROUP" &>/dev/null; then
        echo "  → $GROUP already exists"
    else
        ipa group-add "$GROUP" --desc="$GROUP group"
        echo "  → Created $GROUP"
    fi
done

# Create custom privilege for account-ops
echo ""
echo "Creating custom privilege '$CUSTOM_PRIVILEGE_NAME'..."
if ipa privilege-show "$CUSTOM_PRIVILEGE_NAME" &>/dev/null; then
    echo "  → Privilege already exists"
else
    ipa privilege-add "$CUSTOM_PRIVILEGE_NAME" --desc="Manage users, groups, and ACLs without system admin access"
    echo "  → Created privilege"
fi

# Add permissions to the privilege
echo "Adding permissions to Account Operations Privilege..."
PERMISSIONS=(
    "System: Add Users"
    "System: Modify Users"
    "System: Remove Users"
    "System: Read User Membership"
    "System: Manage User Passwords"
    "System: Add Groups"
    "System: Modify Groups"
    "System: Remove Groups"
    "System: Read Groups"
    "System: Modify Group membership"
    "System: Add Automember Rebuild Membership Task"
    "System: Add HBAC rule"
    "System: Modify HBAC rule"
    "System: Remove HBAC rule"
    "System: Read HBAC rules"
)

for PERM in "${PERMISSIONS[@]}"; do
    ipa privilege-add-permission "$CUSTOM_PRIVILEGE_NAME" --permissions="$PERM" 2>/dev/null || true
done

# Create custom role for account-ops
echo ""
echo "Creating role '$CUSTOM_ROLE_NAME'..."
if ipa role-show "$CUSTOM_ROLE_NAME" &>/dev/null; then
    echo "  → Role already exists"
else
    ipa role-add "$CUSTOM_ROLE_NAME" --desc="Delegated user and group management role"
    echo "  → Created role"
fi

# Assign privilege to role
echo "Assigning privilege to role..."
ipa role-add-privilege "$CUSTOM_ROLE_NAME" --privileges="$CUSTOM_PRIVILEGE_NAME" 2>/dev/null || true

# Assign role to account-ops group
echo "Assigning role to account-ops group..."
ipa role-add-member "$CUSTOM_ROLE_NAME" --groups=account-ops 2>/dev/null || true

# Grant built-in admins group full administrative access
echo ""
echo "Verifying built-in '$BUILTIN_ADMIN_GROUP' group has full privileges..."
ipa role-add-member "User Administrator" --groups="$BUILTIN_ADMIN_GROUP" 2>/dev/null || true
ipa role-add-member "IT Security Specialist" --groups="$BUILTIN_ADMIN_GROUP" 2>/dev/null || true
ipa role-add-member "IT Specialist" --groups="$BUILTIN_ADMIN_GROUP" 2>/dev/null || true

echo ""
echo "✓ Groups and privileges created successfully"
