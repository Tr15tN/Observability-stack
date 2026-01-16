#!/bin/bash
# Script to update Ansible inventory from Terraform outputs

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TERRAFORM_DIR="$SCRIPT_DIR/../../terraform"
INVENTORY_FILE="$SCRIPT_DIR/../inventory/hosts.yml"

echo "🔄 Updating Ansible inventory from Terraform outputs..."

cd "$TERRAFORM_DIR"

# Check if Terraform has been applied
if [ ! -f terraform.tfstate ]; then
    echo "❌ Error: Terraform state not found. Run 'terraform apply' first."
    exit 1
fi

# Get VM information from Terraform
VM_INFO=$(terraform output -json vm_instances 2>/dev/null)

if [ -z "$VM_INFO" ]; then
    echo "❌ Error: Could not get VM information from Terraform."
    exit 1
fi

# Generate inventory file
cat > "$INVENTORY_FILE" << 'EOF'
---
# Ansible Inventory
# Auto-generated from Terraform outputs
# Run: ansible/scripts/update-inventory.sh to regenerate

all:
  children:
EOF

# Parse JSON and generate inventory (requires jq)
if command -v jq &> /dev/null; then
    declare -A group_hosts
    group_order=("load_balancer" "web_servers" "app_servers" "jenkins" "monitoring")

    add_host() {
        local group="$1"
        local name="$2"
        local external_ip="$3"
        local role="$4"
        local internal_ip="$5"
        group_hosts["$group"]+=$'        '"$name"$':\n'
        group_hosts["$group"]+=$'          ansible_host: '"$external_ip"$'\n'
        group_hosts["$group"]+=$'          ansible_user: devops\n'
        group_hosts["$group"]+=$'          role: '"$role"$'\n'
        group_hosts["$group"]+=$'          internal_ip: '"$internal_ip"$'\n'
    }

    while IFS='|' read -r role name external_ip internal_ip; do
        case "$role" in
            all-in-one)
                add_host "load_balancer" "$name" "$external_ip" "$role" "$internal_ip"
                add_host "web_servers" "$name" "$external_ip" "$role" "$internal_ip"
                add_host "app_servers" "$name" "$external_ip" "$role" "$internal_ip"
                add_host "jenkins" "$name" "$external_ip" "$role" "$internal_ip"
                ;;
            load-balancer)
                add_host "load_balancer" "$name" "$external_ip" "$role" "$internal_ip"
                ;;
            web-server-1|web-server-2)
                add_host "web_servers" "$name" "$external_ip" "$role" "$internal_ip"
                ;;
            app-server)
                add_host "app_servers" "$name" "$external_ip" "$role" "$internal_ip"
                ;;
            jenkins)
                add_host "jenkins" "$name" "$external_ip" "$role" "$internal_ip"
                ;;
            monitoring)
                add_host "monitoring" "$name" "$external_ip" "$role" "$internal_ip"
                ;;
            *)
                ;;
        esac
    done < <(echo "$VM_INFO" | jq -r 'to_entries[] | "\(.value.role)|\(.value.name)|\(.value.external_ip)|\(.value.internal_ip)"')

    for group in "${group_order[@]}"; do
        if [ -n "${group_hosts[$group]:-}" ]; then
            {
                echo "    $group:"
                echo "      hosts:"
                echo -n "${group_hosts[$group]}"
            } >> "$INVENTORY_FILE"
        fi
    done
else
    echo "⚠️  jq not found. Please install jq or manually update inventory/hosts.yml"
    echo "VM information from Terraform:"
    terraform output vm_instances
fi

echo "✅ Inventory updated: $INVENTORY_FILE"
echo ""
echo "To verify, run: ansible-inventory --list"

