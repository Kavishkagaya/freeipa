#!/bin/bash
set -euo pipefail

#=============================================================================
# CONFIGURATION
#=============================================================================
# Hostgroup for login-enabled servers
LOGIN_HOSTGROUP="login-servers"

# Groups with login access to login-servers
LOGIN_GROUPS=("students" "postgrads" "lecturers")

# Admin group (logs in everywhere)
ADMIN_GROUP="admins"

# Groups with full sudo access on login-servers
SUDO_FULL_GROUPS_LOGIN=("lecturers")

# Groups with full sudo access everywhere
SUDO_FULL_GROUPS_ALL=("admins")

#=============================================================================
# SCRIPT START
#=============================================================================
echo "=========================================="
echo "FreeIPA: Creating Access Policies"
echo "=========================================="

# Create hostgroup for login servers
echo "Creating hostgroup '$LOGIN_HOSTGROUP'..."
if ipa hostgroup-show "$LOGIN_HOSTGROUP" &>/dev/null; then
    echo "  → $LOGIN_HOSTGROUP already exists"
else
    ipa hostgroup-add "$LOGIN_HOSTGROUP" --desc="Servers that allow human login"
    echo "  ✓ Created $LOGIN_HOSTGROUP"
fi

echo ""
echo "=========================================="
echo "Creating HBAC Rules"
echo "=========================================="

# Disable default allow_all rule if it exists
echo "Disabling default allow_all HBAC rule..."
ipa hbacrule-disable allow_all 2>/dev/null || echo "  → allow_all already disabled or doesn't exist"
echo ""

# HBAC: Allow specific groups to login to login-servers
for GROUP in "${LOGIN_GROUPS[@]}"; do
    RULE_NAME="${GROUP}-login"
    echo "Creating HBAC rule: $RULE_NAME..."

    if ipa hbacrule-show "$RULE_NAME" &>/dev/null; then
        echo "  → $RULE_NAME already exists"
    else
        ipa hbacrule-add "$RULE_NAME" --desc="Allow $GROUP to login to designated servers"
        echo "  ✓ Created $RULE_NAME"
    fi

    ipa hbacrule-mod "$RULE_NAME" --usercat= --hostcat= --servicecat=login 2>/dev/null || true
    ipa hbacrule-add-user "$RULE_NAME" --groups="$GROUP" 2>/dev/null || true
    ipa hbacrule-add-host "$RULE_NAME" --hostgroups="$LOGIN_HOSTGROUP" 2>/dev/null || true
    ipa hbacrule-enable "$RULE_NAME" 2>/dev/null || true
    echo "  ✓ Enabled $RULE_NAME"
    echo ""
done

# HBAC: Allow admins to login everywhere
ADMIN_RULE="admins-login-all"
echo "Creating HBAC rule: $ADMIN_RULE..."
if ipa hbacrule-show "$ADMIN_RULE" &>/dev/null; then
    echo "  → $ADMIN_RULE already exists"
else
    ipa hbacrule-add "$ADMIN_RULE" --desc="Allow admins to login to all hosts"
    echo "  ✓ Created $ADMIN_RULE"
fi

ipa hbacrule-mod "$ADMIN_RULE" --usercat= --hostcat=all --servicecat=all 2>/dev/null || true
ipa hbacrule-add-user "$ADMIN_RULE" --groups="$ADMIN_GROUP" 2>/dev/null || true
ipa hbacrule-enable "$ADMIN_RULE" 2>/dev/null || true
echo "  ✓ Enabled $ADMIN_RULE"
echo ""

# Note: account-ops gets NO HBAC rule (cannot login to servers)
echo "NOTE: account-ops group has NO login access to servers (by design)"

echo ""
echo "=========================================="
echo "Creating Sudo Rules"
echo "=========================================="

# Create sudo command group for ALL commands
SUDO_CMDGROUP="all-commands"
echo "Creating sudo command group: $SUDO_CMDGROUP..."
if ipa sudocmdgroup-show "$SUDO_CMDGROUP" &>/dev/null; then
    echo "  → $SUDO_CMDGROUP already exists"
else
    ipa sudocmdgroup-add "$SUDO_CMDGROUP" --desc="All commands"
    echo "  ✓ Created $SUDO_CMDGROUP"
fi
ipa sudocmdgroup-add-member "$SUDO_CMDGROUP" --sudocmds=ALL 2>/dev/null || true
echo ""

# Create sudo rules for groups with full access on login-servers
for GROUP in "${SUDO_FULL_GROUPS_LOGIN[@]}"; do
    SUDO_RULE="${GROUP}-full-sudo"
    echo "Creating sudo rule: $SUDO_RULE..."

    if ipa sudorule-show "$SUDO_RULE" &>/dev/null; then
        echo "  → $SUDO_RULE already exists"
    else
        ipa sudorule-add "$SUDO_RULE" --desc="Grant $GROUP full sudo access on login servers"
        echo "  ✓ Created $SUDO_RULE"
    fi

    ipa sudorule-add-user "$SUDO_RULE" --groups="$GROUP" 2>/dev/null || true
    ipa sudorule-mod "$SUDO_RULE" --hostcat= 2>/dev/null || true
    ipa sudorule-add-host "$SUDO_RULE" --hostgroups="$LOGIN_HOSTGROUP" 2>/dev/null || true
    ipa sudorule-mod "$SUDO_RULE" --cmdcat=all 2>/dev/null || true
    ipa sudorule-add-option "$SUDO_RULE" --sudooption='!authenticate' 2>/dev/null || true
    echo "  ✓ Configured $SUDO_RULE (login-servers only)"
    echo ""
done

# Create sudo rules for groups with full access everywhere
for GROUP in "${SUDO_FULL_GROUPS_ALL[@]}"; do
    SUDO_RULE="${GROUP}-full-sudo"
    echo "Creating sudo rule: $SUDO_RULE..."

    if ipa sudorule-show "$SUDO_RULE" &>/dev/null; then
        echo "  → $SUDO_RULE already exists"
    else
        ipa sudorule-add "$SUDO_RULE" --desc="Grant $GROUP full sudo access on all hosts"
        echo "  ✓ Created $SUDO_RULE"
    fi

    ipa sudorule-add-user "$SUDO_RULE" --groups="$GROUP" 2>/dev/null || true
    ipa sudorule-mod "$SUDO_RULE" --hostcat=all 2>/dev/null || true
    ipa sudorule-mod "$SUDO_RULE" --cmdcat=all 2>/dev/null || true
    ipa sudorule-add-option "$SUDO_RULE" --sudooption='!authenticate' 2>/dev/null || true
    echo "  ✓ Configured $SUDO_RULE (all hosts)"
    echo ""
done

# Note: students, postgrads, and account-ops get NO sudo rules
echo "NOTE: students, postgrads, and account-ops have NO sudo access (by design)"

echo ""
echo "=========================================="
echo "✓ Access Policies Created Successfully"
echo "=========================================="
echo ""
echo "IMPORTANT NEXT STEPS:"
echo ""
echo "1. Add hosts to '$LOGIN_HOSTGROUP' hostgroup:"
echo "   ipa hostgroup-add-member $LOGIN_HOSTGROUP --hosts=server1.example.com"
echo "   ipa hostgroup-add-member $LOGIN_HOSTGROUP --hosts=server2.example.com"
echo ""
echo "2. Test HBAC rules:"
echo "   ipa hbactest --user=jsmith --host=server1.example.com --service=sshd"
echo ""
echo "3. Verify sudo configuration:"
echo "   ipa sudorule-find"
echo ""
