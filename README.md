# FreeIPA Access Control Configuration

Complete FreeIPA configuration scripts for managing users, groups, HBAC rules, and sudo policies with delegated administration.

## Overview

### User Groups
- **students** - Undergraduate students (login: yes, home: /home, sudo: no)
- **postgrads** - Postgraduate students (login: yes, home: /home, sudo: no)
- **lecturers** - Teaching staff (login: yes, home: /home2, sudo: full)
- **account-ops** - Account operators (login: no, home: /home2, sudo: no, Web UI: user management only)
- **admins** - System administrators (login: everywhere, home: /home2, sudo: full)

### Access Matrix

| Group       | Server Login      | Home Dir | Sudo  | Web UI Access        |
|-------------|-------------------|----------|-------|----------------------|
| students    | login-servers     | /home    | No    | No                   |
| postgrads   | login-servers     | /home    | No    | No                   |
| lecturers   | login-servers     | /home2   | Full  | No                   |
| account-ops | **NO**            | /home2   | No    | User/Group mgmt only |
| admins      | **ALL HOSTS**     | /home2   | Full  | Full admin           |

## Prerequisites

### Environment
- FreeIPA server installed and running
- `ipa` CLI tools available
- Bash 4.0+
- Administrative credentials

### Required Permissions
Run as FreeIPA admin:

```bash
kinit admin
```

## Quick Start

### 1. Create Groups and Privileges
```bash
chmod +x 00-create-groups.sh
./00-create-groups.sh
```

Creates the 4 user groups (students, postgrads, lecturers, account-ops) and configures delegated administration.

### 2. Create Access Policies
```bash
chmod +x 01-create-access-policies.sh
./01-create-access-policies.sh
```

Creates HBAC rules, sudo rules, and the `login-servers` hostgroup.

**IMPORTANT**: Add your servers to the hostgroup:
```bash
ipa hostgroup-add-member login-servers --hosts=server1.example.com
ipa hostgroup-add-member login-servers --hosts=server2.example.com
```

### 3. Prepare User CSV
Edit `users.csv` with your user data:
```csv
username,first,last,email,password,group
jsmith,John,Smith,jsmith@example.com,SecurePass123!,students
```

### 4. Create Users
```bash
chmod +x 02-add-users-from-csv.sh
./02-add-users-from-csv.sh users.csv
```

## Configuration

All scripts have configuration sections at the top for easy customization.

### Modify Home Directory Paths

Edit `02-add-users-from-csv.sh`:

```bash
declare -A HOME_DIR_MAP=(
    ["students"]="/home"
    ["postgrads"]="/home"
    ["lecturers"]="/home2"
    ["account-ops"]="/home2"
    ["admins"]="/home2"
    ["newgroup"]="/home3"    # Add new group mapping
)
```

### Add New User Groups

1. Edit `00-create-groups.sh`:
```bash
USER_GROUPS=("students" "postgrads" "lecturers" "account-ops" "newgroup")
```

2. Edit `01-create-access-policies.sh` to add HBAC/sudo rules:
```bash
LOGIN_GROUPS=("students" "postgrads" "lecturers" "newgroup")
```

### Modify Login Hostgroup

Edit `01-create-access-policies.sh`:
```bash
LOGIN_HOSTGROUP="login-servers"  # Change to your preferred name
```

### Change Default Shell

Edit `02-add-users-from-csv.sh`:
```bash
DEFAULT_SHELL="/bin/zsh"  # Change from /bin/bash
```

## Testing

### Test HBAC Rules

```bash
# Test student login (should succeed)
ipa hbactest --user=jsmith --host=server1.example.com --service=sshd

# Test account-ops login (should FAIL)
ipa hbactest --user=fmiller --host=server1.example.com --service=sshd

# Test admin login to any host (should succeed)
ipa hbactest --user=gdavis --host=anyserver.example.com --service=sshd
```

### Test Sudo Access

```bash
# SSH as lecturer (should have sudo)
ssh dbrown@server1.example.com
sudo whoami  # Should return: root

# SSH as student (should NOT have sudo)
ssh jsmith@server1.example.com
sudo whoami  # Should fail
```

### Test Delegated Administration

1. Login to FreeIPA Web UI: `https://ipa.example.com`
2. Use account-ops credentials (e.g., fmiller)
3. Navigate to **Identity → Users** (should work)
4. Try to modify hosts (should be denied)

### Verify Home Directories

```bash
ipa user-show jsmith | grep "Home directory"
# Expected: /home/jsmith

ipa user-show dbrown | grep "Home directory"
# Expected: /home2/dbrown
```

### Check Group Memberships

```bash
ipa group-show students
ipa group-show lecturers
```

## CSV File Format

```csv
username,first,last,email,password,group
jsmith,John,Smith,jsmith@example.com,SecurePass123!,students
```

**Fields:**
- `username` - Login name (required, alphanumeric)
- `first` - First name (required)
- `last` - Last name (required)
- `email` - Email address (required)
- `password` - Initial password (required, use strong passwords)
- `group` - Group membership (required, must exist in FreeIPA)

**Password Requirements:**
- Minimum 8 characters
- Include uppercase, lowercase, numbers, and special characters
- Users should change passwords after first login for security

## Common Tasks

### Add Hosts to Login Servers

```bash
ipa hostgroup-add-member login-servers --hosts=newserver.example.com
```

### Add User to Multiple Groups

```bash
ipa group-add-member lecturers --users=jsmith
ipa group-add-member admins --users=jsmith
```

### Change User Password

```bash
ipa passwd username
```

### Remove User from Group

```bash
ipa group-remove-member students --users=jsmith
```

### Create Additional Hostgroups

```bash
# Create hostgroup
ipa hostgroup-add webservers --desc="Web application servers"

# Add hosts
ipa hostgroup-add-member webservers --hosts=web1.example.com

# Create HBAC rule for new hostgroup
ipa hbacrule-add webadmin-access --desc="Web admins access"
ipa hbacrule-add-user webadmin-access --groups=lecturers
ipa hbacrule-add-host webadmin-access --hostgroups=webservers
ipa hbacrule-enable webadmin-access
```

### Grant Specific Sudo Commands

```bash
# Create command group
ipa sudocmdgroup-add systemctl-restart --desc="Systemctl restart commands"
ipa sudocmdgroup-add-member systemctl-restart --sudocmds='/usr/bin/systemctl restart'

# Create sudo rule
ipa sudorule-add postgrads-systemctl --desc="Allow postgrads to restart services"
ipa sudorule-add-user postgrads-systemctl --groups=postgrads
ipa sudorule-add-host postgrads-systemctl --hostgroups=login-servers
ipa sudorule-add-allow-command postgrads-systemctl --sudocmdgroups=systemctl-restart
```

## Troubleshooting

### Users Cannot Login

**Check HBAC rules:**
```bash
ipa hbacrule-find --user=username
ipa hbactest --user=username --host=$(hostname -f) --service=sshd
```

**Check host is in correct hostgroup:**
```bash
ipa hostgroup-show login-servers
```

**Refresh SSSD cache on client:**
```bash
sss_cache -E
systemctl restart sssd
```

### Sudo Not Working

**Verify sudo rule exists:**
```bash
ipa sudorule-show lecturers-full-sudo
```

**Refresh SSSD on client:**
```bash
systemctl restart sssd
```

**Check user group membership:**
```bash
ipa user-show username --all
```

### Group Does Not Exist Error

**List all groups:**
```bash
ipa group-find
```

**Create missing group:**
```bash
./00-create-groups.sh
```

### Password Policy Issues

**Check password policy:**
```bash
ipa pwpolicy-show
```

**Modify password policy:**
```bash
ipa pwpolicy-mod --minlength=8 --minclasses=3
```

### HBAC Rule Conflicts

**List all HBAC rules:**
```bash
ipa hbacrule-find
```

**Disable conflicting rule:**
```bash
ipa hbacrule-disable rulename
```

## Security Best Practices

1. **Passwords in CSV**: Keep CSV files secure (chmod 600), delete after import
2. **Force password change**: Require users to change initial passwords
3. **Regular audits**: Review group memberships quarterly
4. **Least privilege**: Only grant necessary permissions
5. **Monitor logs**: Check `/var/log/httpd/error_log` for unauthorized access
6. **Backup regularly**: Use `ipa-backup --online --data --logs`

## Maintenance

### Backup Configuration

```bash
# Full backup
ipa-backup --online --data --logs

# Export groups
ipa group-find --all --raw > groups-backup.txt

# Export HBAC rules
ipa hbacrule-find --all --raw > hbac-backup.txt

# Export users
ipa user-find --all --raw > users-backup.txt
```

### Regular Tasks

- Review group memberships (quarterly)
- Audit HBAC rules (monthly)
- Remove inactive users (as needed)
- Update sudo policies (as needed)
- Monitor delegated admin actions (weekly)

## File Structure

```
freeipa/
├── 00-create-groups.sh           # Create groups and privileges
├── 01-create-access-policies.sh  # Create HBAC and sudo rules
├── 02-add-users-from-csv.sh      # Bulk user creation
├── users.csv                      # User data (KEEP SECURE!)
└── README.md                      # This file
```

## Support Resources

- **FreeIPA Documentation**: https://www.freeipa.org/page/Documentation
- **RHEL Identity Management**: https://access.redhat.com/documentation/en-us/red_hat_enterprise_linux/8/html/configuring_and_managing_identity_management/
- **Check logs**: `/var/log/httpd/error_log`, `/var/log/krb5kdc.log`
- **Test connectivity**: `ipa ping`
- **Verify Kerberos**: `klist`

## License

These scripts are provided as-is for educational and production use.
