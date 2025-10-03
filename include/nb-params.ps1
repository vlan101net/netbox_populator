# vCenter Server URL
$vcenterServer = ''

# Netbox Base URL
$baseUrl = ''


<# 
    Set API Headers for Netbox Connection
    Update the environment variable to match your API environment variable name
#>
$global:headers = New-Object "System.Collections.Generic.Dictionary[[String],[String]]"
$headers.Add("Authorization", "Token $($env:nb_api_key)")
$headers.Add("Content-Type", 'application/json')
$headers.Add("Accept", 'application/json')

<#
    Netbox paths for the different functions required
#>
# IPAM
$ipAddrURL = "api/ipam/ip-addresses"

# Devices
$mfgURL = "api/dcim/manufacturers"
$modelURL = "api/dcim/device-types"
$deviceInterfacesURL = "api/dcim/interfaces"
$deviceURL = "api/dcim/devices"

# Virtualization
$clusterURL = "api/virtualization/clusters"
$vmInterfacesURL = "api/virtualization/interfaces"
$vmURL = "api/virtualization/virtual-machines"
