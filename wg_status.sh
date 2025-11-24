#!/usr/local/bin/bash

# Function to display ping results with color coding
ping_ip() {
    local ip="$1"

    # Use ping to check connectivity
    if ping -c 1 -w 1 "$ip" > /dev/null; then
        echo -e "\033[0;32mping OK\033[0m"  # Green for OK
    else
        echo -e "\033[0;31mping failed\033[0m"  # Red for failed
    fi
}

# Initialize an associative array for peer aliases
declare -A peer_aliases

# Read the WireGuard configuration file and populate the alias map
while IFS= read -r line; do
    if [[ $line == \#*Alias=* ]]; then
        alias_name="${line#*Alias=}"  # Extract alias name
        read -r public_key_line  # Read the next line
        public_key="${public_key_line#PublicKey = }"  # Extract public key
        peer_aliases["$public_key"]="$alias_name"  # Map alias to public key
    fi
done < /etc/wireguard/wg0.conf

# Start the ping result section
#echo -e "\n### Ping Results ###"

# Store the output of wg command
wg_output=$(wg)

# Initialize variables
endpoint=""
wg_address=""
latest_handshake_found=false

# Read the wg output line by line
echo "$wg_output" | while IFS= read -r line; do
    # Print the original line as is 
    echo "$line"


# Print peer alias if found
    if echo "$line" | grep -q '^peer:'; then
        public_key=$(echo "$line" | awk '{print $2}')  # Get the public key for the current peer
        alias=${peer_aliases[$public_key]}  # Look up the alias
        if [[ -n "$alias" ]]; then
            echo "  Alias: $alias"  # Print the alias
        fi
    fi



    # Check if the line contains an endpoint
    if echo "$line" | grep -q '^  endpoint:'; then
        endpoint=$(echo "$line" | awk '{print $2}' | cut -d ':' -f 1)  # Extract the endpoint address
    fi

    # Check if the line contains allowed ips
    if echo "$line" | grep -q '^  allowed ips:'; then
        # Print the allowed ips line
#        echo "$line"
        
        # Extract IP addresses and find the valid ones
        while read -r ip; do
            if [[ "$ip" == */32 ]]; then
                wg_address=${ip%%/*}  # Get the pure IP from CIDR notation
#                echo "  WireGuard Address: $wg_address"
            fi
        done <<< "$(echo "$line" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/32)?')"
    fi

    # Check for the latest handshake
    if echo "$line" | grep '^  latest handshake:' | grep -v 'hour' | grep -qv 'day'; then
        latest_handshake_found=true  # Indicate that a handshake exists
#        echo "$line"  # Print the latest handshake line
    fi

    # If a latest handshake is found, ping the WireGuard address
    if $latest_handshake_found && [[ -n "$wg_address" ]]; then
        echo -n "  $wg_address: "
        ping_ip "$wg_address"  # Call the ping function with the WireGuard address
        latest_handshake_found=false
    fi

    # Reset for the next peer context
    if echo "$line" | grep -q '^peer:'; then
        endpoint=""
        latest_handshake_found=false  # Reset for the next peer context
        wg_address=""  # Clear the WireGuard address for the next peer
    fi
done
