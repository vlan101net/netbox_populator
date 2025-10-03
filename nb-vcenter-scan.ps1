# Check if IP Address Exists in Netbox
function Get-IPAddressExists($ipAddr) {
    <#
    .SYNOPSIS
        Function to Check if the IP address exists in Netbox.
    .DESCRIPTION
        The function will get all the IP Addresses in Netbox and check if the IP address matches.
    #>

    # Get all IP Address from Netbox
    $getIP = (Invoke-RestMethod -Uri $baseUrl/$ipAddrURL/?limit=1000000 -Headers $headers).results

    # Check if the IP Address received exists in Netbox.  $found = 0 means not found.
    # If found, $found stores the IP address ID for return
    $found = 0
    foreach ($ip in $getIP) {
        if ($ip.address -eq $ipAddr) {
            $found = $ip.id
        }
    }

    # Return either 0 for not found or the IP Address ID
    return $found
}

# Check if Manufacturer Exists in Netbox
function Get-Mfg($hostMFG) {
    <#
    .SYNOPSIS
        Function to Check if the manufacturer already exists in Netbox or needs to be created.
    .DESCRIPTION
        The function will get all the manufacturer from Netbox and check if it already exists.
        If the model doesn't exist, it will be created.
    #>

    # Change Dell Inc. to Dell since their hardware doesn't standardize
    if ($hostMFG -eq "Dell Inc.") {
        $hostMFG = "Dell"
    }

    # Get existing manufacturers from Netbox
    $getMFG = (Invoke-RestMethod -Uri $baseUrl/$mfgURL/?limit=1000000 -Headers $headers).results

    # Check if the manufacturer alread exists in Netbox.  $found = 0 means the model isn't found.
    $found = 0
    foreach ($mfg in $getMFG) {
        if ($mfg.Name -eq $hostMFG) {
            # If the manufacturer was found, save the ID to return to calling function
            $found = $mfg.id
        }
    }

    # If the manufacturer isn't found, create it.
    if ($found -eq 0) {
        # The slug can't have any spaces so we replace those with hyphens
        $slug = ($hostMFG).replace(" ","-")

        # Create array of details for manufacturer
        $mfgDetail = @{
            name=$hostMFG
            slug=$slug
        }

        # Convert manufacturer details to JSON
        $mfgJson = $mfgDetail | ConvertTo-Json

        # Create the new manufacturer in Netbox
        $newMFG = Invoke-RestMethod -Uri $baseUrl/$mfgURL/ -Method Post -Headers $headers -Body $mfgJson
        # Save the new manufacturer ID to return to the calling function
        $found = $newMFG.id
    }

    # Return the manufacturer ID to the calling function
    return $found
}

# Check if Manufacturer Exists in Netbox
function Get-Model([string]$hostModel, $mfg) {
    <#
    .SYNOPSIS
        Function to Check if the device model already exists in Netbox or needs to be created.
    .DESCRIPTION
        The function will get all the device types (models) from Netbox and check if it already exists.
        If the model doesn't exist, it will be created.
    #>

    # Get existing device types (models) from Netbox
    $getModel = (Invoke-RestMethod -Uri $baseUrl/$modelURL/?limit=1000000 -Headers $headers).results

    # Check if the device type (model) alread exists in Netbox.  $found = 0 means the model isn't found.
    $found = 0
    foreach ($model in $getModel) {
        if ($model.model -eq $hostModel) {
            # If the model was found, save the ID to return to calling function
            $found = $model.id
        }
    }

    # If the device type (model) isn't found, create it.
    if ($found -eq 0) {
        # The slug can't have any spaces so we replace those with hyphens
        $slug = ($hostModel).replace(" ","-")

        # Create array of details for model
        $modelDetail = @{
            manufacturer=$mfg
            model=$hostModel
            slug=$slug
        }

        # Convert the model details to JSON
        $modelJson = $modelDetail | ConvertTo-Json

        # Create the new model in Netbox
        $newModel = Invoke-RestMethod -Uri $baseUrl/$modelURL/ -Method Post -Headers $headers -Body $modelJson
        # Save the new model ID to return to the calling function
        $found = $newModel.id
    }

    # Return the model ID to the calling function
    return $found
}

# Build Cluster Objects
function Add-Cluster() {
    <#
    .SYNOPSIS
        Create or Update vCenter Clusters in Netbox.
    .DESCRIPTION
        The function will get all clusters defined on the vCenter server.  It will then check if
        the Cluster exists in Netbox already.  If the cluster exists, all data will be updated.
        If the cluster doesn't exist, it will be created.
    #>

    # Set Tenant to Tagg-North
    $tenant = 1

    # Get Existing Clusters from Netbox
    $getCluster = (Invoke-RestMethod -Uri $baseUrl/$clusterURL/?limit=1000000 -Headers $headers).results
    
    # Get Clusters from vCenter
    $vmClusters = Get-Cluster

    # Counter for Completion percent
    $i = 1
    
    # Check each cluster name to set the apppriate version.  This is terrible workaround.
    foreach ($vmCluster in $vmClusters) {
        if ($vmCluster.Name -match "6\.0") {
            $clusterType = 1
        }
        elseif ($vmCluster.Name -match "6\.7") {
            $clusterType = 2
        }

        # Create an array object to store the vCenter cluster details to be added to Netbox
        $cluster = @{
            name=$vmCluster.Name
            type=$clusterType
            tenant=$tenant
        }
        
        # Convert the cluster details to JSON for the API call
        $clusterJson = $cluster | ConvertTo-Json
        
        # This section will check if the cluster already exists in Netbox.  If so, the ID from Netbox
        # is saved to $found for reference when updating.
        $found = 0
        foreach ($cluster in $getCluster) {
            if ($cluster.Name -eq $vmCluster.name) {
                $found = $cluster.id
            }
        }
        
        # If $found is greater than 0, we the cluster was found in Netbox and the ID can be used for updating.
        # Otherwise the cluster will be created in Netbox.
        if ($found -gt 0) {
            $setCluster = Invoke-RestMethod -Uri $baseUrl/$clusterURL/$found/ -Method Patch -Headers $headers -Body $clusterJson
        }
        else {
            $setCluster = Invoke-RestMethod -Uri $baseUrl/$clusterURL/ -Method Post -Headers $headers -Body $clusterJson
        }

        Write-Progress -Id 1 -ParentId 0 -Activity "Processing Clusters" -Status "Progress:" -PercentComplete ($i/$vmClusters.count*100)
        $i++
    }
}

# Create VM Interfaces
function Add-VMInterface($vmNicDetail, $vmId) {
    <#
    .SYNOPSIS
        Create or Update VM Network Interfaces in Netbox.
    .DESCRIPTION
        The function will receive VM NIC Details from the calling function and compare to Netbox data.
        If the VM NIC exists it will be updated with the current data.  If the VM NIC doesn't exist, it
        will be created.
    #>

    # Get all VM Interfaces from Netbox
    $getVMInterfaces = (Invoke-RestMethod -Uri $baseUrl/$vmInterfacesURL/?limit=1000000 -Headers $headers).results

    # Loop through each VM NIC attached to the VM for processing
    foreach ($vmNic in $vmNicDetail) {
        # Create an array of the NIC details for Netbox
        $nicDetails = @{
            name=$vmNic.Network
            virtual_machine=$vmId
            enabled=$TRUE
            mac_address=$vmNic.MacAddress
        }

        # Convert the NIC details to JSON
        $nicJson = $nicDetails | ConvertTo-Json

        # Check if the NIC already exists in Netbox.  $found = 0 means not found.
        $found = 0
        foreach ($nbVMNic in $getVMInterfaces) {
            # Existing in Netbox means Name matches for that particular VM (names can exist more than once)
            if ($nbVMNic.Name -eq $vmNic.Network -and $nbVMNic.virtual_machine.id -eq $vmId) {
                $found = $nbVMNic.Id
            }
        }

        # If the NIC was found, update the details
        if ($found -gt 0) {
            $setVMNic = Invoke-RestMethod -Uri $baseUrl/$vmInterfacesURL/$found/ -Method Patch -Headers $headers -Body $nicJson
        }
        # Since the NIC wasn't found, we need to create it
        else {
            $setVMNic = Invoke-RestMethod -Uri $baseUrl/$vmInterfacesURL/ -Method Post -Headers $headers -Body $nicJson
        }
    }
}

# Parse VMs in VCenter
function Add-VMs($vms) {
    <#
    .SYNOPSIS
        Create or Update VM in Netbox.
    .DESCRIPTION
        The function will get all running VMs from vCenter and create or update the VMs and
        networking details in Netbox.  
    #>

    # Get all Clusters from Netbox
    $getCluster = (Invoke-RestMethod -Uri $baseUrl/$clusterURL/?limit=1000000 -Headers $headers).results
    # Get all VMs from vCenter
    $vms = Get-VM | Where {$_.PowerState -eq "PoweredOn"}

    # Counter for VM Progress
    $i = 1 
    # Loop through each VM found in vCenter to add or update Netbox record
    foreach ($vm in $vms) {
        # Set Tenant to Tagg-North.  This should be updated in the future to be more dynamic.
        $tenant = 1

        # Get DNS Name of VM
        $dnsName = $vm.ExtensionData.Guest.Hostname
        if ($dnsName) {
            $dnsName = $dnsName.ToLower()
        }

        # Check if the DNS name of the VM includes the DNS Suffix, if not add LeSaint suffix
        if ($dnsName -Match "\.") {
            $fqdn = 1
        }
        else {
            if ($tenant -eq 1) {
                $dnsName = "$($dnsName).corp.lesaint.com"
            }
        }

        # Get Notes Field for Description
        $description = Get-VM $vm | Select -ExpandProperty Notes

        # Get the Cluster Name that the VM exists in
        $clusterName = (get-cluster -vm $vm.name).Name

        # Find the Cluster ID of the VM
        foreach ($cluster in $getCluster) {
            if ($cluster.Name -eq $clusterName) {
                $clusterID = $cluster.id
            }
        }

        # Create an array of the VM details for adding to Netbox
        $vmDetail = @{
            name=$vm.name
            status="active"
            role=3      # Role 3 -eq Sever in LeSaint Netbox Instance
            tenant=$tenant
            vcpus=$vm.NumCpu
            memory=$vm.MemoryMB
            disk=[int]$vm.ProvisionedSpaceGB
            cluster=$clusterID 
        }

        # Convert the VM Details to JSON
        $vmJson = $vmDetail | ConvertTo-Json

        # Get all existing VMs from Netbox
        $getVMs = (Invoke-RestMethod -Uri $baseUrl/$vmURL/?limit=1000000 -Headers $headers).results

        # Check if the VM exists in Netbox.  $found = 0 means not found.
        $found = 0
        foreach ($getVM in $getVMs) {
            if ($getVM.Name -eq $vm.Name) {
                $found = $getVM.id
            }
        }

        # If the VM was found, update the Netbox details from vCenter
        if ($found -gt 0) {
            $setVM = Invoke-RestMethod -Uri $baseUrl/$vmURL/$found/ -Method Patch -Headers $headers -Body $vmJson
        }
        # VM was not found, create a new record
        else {
            $setVM = Invoke-RestMethod -Uri $baseUrl/$vmURL/ -Method Post -Headers $headers -Body $vmJson
        }

        # Get VM Networking Details
        $netDetail = $vm.ExtensionData.Guest.Net | Where {$_.IpAddress -ne $null}

        # Loop through all networking details to determine if it should be added to 
        foreach ($detail in $netDetail) {
            # $idx is used to reference IP Addressing details with multiple IPs
            $idx = 0

            # Loop through each IP Address for processing
            foreach ($ipAddress in $detail.IpAddress) {
                # Ensure the IP address found is an IPv4 address and not an Automatic Private IP Address
                if (([IPAddress]$ipAddress).AddressFamily -eq "InterNetwork" -And $ipAddress -notlike "169.254.*") {
                    # Create or Update the Guest Interface in Netbox
                    Add-VMInterface $detail $setVM.id

                    # Get an Updated list of VM interfaces from Netbox
                    $getVMNics = (Invoke-RestMethod -Uri $baseUrl/$vmInterfacesURL/?limit=1000000 -Headers $headers).results

                    # Get the VM interface ID from Netbox for the VM guest interface
                    foreach ($getVMNic in $getVMNics) {
                        if ($getVMNic.Name -eq $detail.Network -and $getVMNic.virtual_machine.id -eq $setVM.id) {
                            $vmNicID = $getVMNic.id
                        }
                    }
                    
                    # Get the Subnet Mask, in CIDR notation, for the VM
                    $mask = $detail | Select @{N="Mask";E={$_.IpConfig.IpAddress[$idx].PrefixLength}}
                    # Create the IP Address object in CIDR notation
                    $ipAddr = "$($ipAddress)/$($mask.Mask[0])"

                    # Create an array for the IP Address information
                    $cidrAddr = @{
                        address=$ipAddr
                        description=$description
                        dns_name=$dnsName
                        tenant=$tenant
                        assigned_object_type="virtualization.vminterface"   # Define VM interface as type
                        assigned_object_id=$vmNicID                         # Define the VM interface to attach IP Address to
                    }

                    # Check if the IP address already exists in Netbox
                    $ipID = Get-IPAddressExists $ipAddr

                    # Convert IP Address array to JSON
                    $ipaddrJson = $cidrAddr | ConvertTo-Json

                    # If the IP Address exists, update the data
                    if ($ipID -gt 0) {
                        $setIP = Invoke-RestMethod -Uri $baseUrl/$ipAddrURL/$ipID/ -Method Patch -Headers $headers -Body $ipaddrJson
                    }
                    # if the IP Address doesn't exist, create it
                    else {
                        $setIP = Invoke-RestMethod -Uri $baseUrl/$ipAddrURL/ -Method Post -Headers $headers -Body $ipaddrJson
                    }
                }

                # Increment our index for referencing the IP addresses
                $idx++
            }
        }
        Write-Progress -Id 3 -ParentId 0 -Activity "Processing VMs" -Status "Progress:" -PercentComplete ($i/$vms.count*100)
        $i++
    }
}

# Add Host IP Addresses
function Add-VMHostIPAddress($vmNIC, $nbNicID) {
    <#
    .SYNOPSIS
        Create or Update VM Host IP Address in Netbox.
    .DESCRIPTION
        The function will create or update the VM Host IP Address and attached to the VM Host.  
    #>

    # Get the VM Host Subnet Mask in CIDR Notation
    $cidrMask = Format-IpAddressToMaskLength $vmNIC.SubnetMask

    # Save IP Address and Subnet Mask in CIDR notation
    $ipAddr = "$($vmNIC.IP)/$($cidrMask)"

    # Set Tenant to Tagg-North.  Needs to get updated to Dynamic
    $tenant = 1

    # Check if the IP Address already exists in Netbox
    $ipID = Get-IPAddressExists $ipAddr

    # Create a description for the IP Address for documentation purposes
    $description = "$($vmNIC.VMHost) - $($vmNIC.Name)"

    # Create an array of IP addressing information for creation or update
    $cidrAddr = @{
        address=$ipAddr
        description=$description
        tenant=$tenant
        assigned_object_type="dcim.interface"       # Interface Type for VM Host Device
        assigned_object_id=$nbNicID                 # VM Host to attach the IP Address
    }

    # Convert the IP Address information to JSON
    $ipaddrJson = $cidrAddr | ConvertTo-Json

    # If the IP Address exists in Netbox, update it
    if ($ipID -gt 0) {
        $setIP = Invoke-RestMethod -Uri $baseUrl/$ipAddrURL/$ipID/ -Method Patch -Headers $headers -Body $ipaddrJson
    }
    # Since the IP Address doesn't exist, create it
    else {
        $setIP = Invoke-RestMethod -Uri $baseUrl/$ipAddrURL/ -Method Post -Headers $headers -Body $ipaddrJson
    }
}

# Create VM Host Interfaces
function Add-HostInterfaces($nbHost, $vmHostName) {
    <#
    .SYNOPSIS
        Create or Update VM Host Interfaces in Netbox.
    .DESCRIPTION
        The function will create or update the VM Host Intercaes.  
    #>

    # Retrieve all NICs from VM Host
    $vmNICs = Get-VMHost $vmHostName | Get-VMHostNetworkAdapter

    # Loop through each NIC for processing
    foreach ($vmNIC in $vmNICS) {
        # Determine if the NIC is physical and set it to 1Gbe with a blank description
        if ($vmNIC.Id -match "PhysicalNic") {
            $nicType = "1000base-t"
            $description = ""
        }
        # Determine if the NIC is virtual (i.e. VMKernal NICs) and include PortGroup
        elseif ($vmNIC.Id -match "VirtualNic" ) {
            $nicType = "virtual"
            $description = "PortGroup: $($vmNIC.PortGroupName)"
        }

        # Check if vMotion is Enabled on the NIC
        if ($vmNIC.VMotionEnabled) {
            $description = $description + " | vMotion: Enabled"
        }

        # Create array of the VM Host NIC Details
        $nicDetail = @{
            name=$vmNIC.Name
            type=$nicType
            device=$nbHost
            mac_address=$vmNIC.Mac
            description=$description
        }

        # Convert the VM Host NIC details to JSON
        $nicJson = $nicDetail | ConvertTo-Json

        # Get all device interfaces from Netbox to check for duplicates
        $getInterfaces = (Invoke-RestMethod -Uri $baseUrl/$deviceInterfacesURL/?limit=1000000 -Headers $headers).results

        # Check if the Interface already exists in Netbox.  $found = 0 means not found
        $found = 0
        foreach ($intf in $getInterfaces) {
            # Name and host must match since Names can be duplicated
            if ($intf.Name -eq $vmNIC.Name -and $intf.device.id -eq $nbHost) {
                $found = $intf.id
            }
        }
    
        # If the NIC was found, update it in Netbox
        if ($found-gt 0) {
            $setNIC = Invoke-RestMethod -Uri $baseUrl/$deviceInterfacesURL/$found/ -Method Patch -Headers $headers -Body $nicJson
        }
        # The NIC wasn't found so create it in Netbox
        else {
            $setNIC = Invoke-RestMethod -Uri $baseUrl/$deviceInterfacesURL/ -Method Post -Headers $headers -Body $nicJson
        }

        # If the NIC has an IP address, we will add that to Netbox and attach to the NIC
        if ($vmNIC.IP) {
            Add-VMHostIPAddress $vmNIC $setNIC.id
        }
        
    }
}

# Build VM Hosts
function Add-Hosts {
    <#
    .SYNOPSIS
        Create or Update VM Host in Netbox.
    .DESCRIPTION
        The function will create or update the VM Host in Netbox.  
    #>

    # Get all VM Hosts from vCenter
    $vmHosts = Get-VMHost
    # Set Netbox device role to VM Host
    $deviceRole = 6
    # Set Netbox site to USILROM1
    $deviceSite = 6

    # Get Existing devices from Netbox to see if VM Host already exists
    $getDevices = (Invoke-RestMethod -Uri $baseUrl/$deviceURL/?limit=1000000 -Headers $headers).results
    # Get Existing VM clusters from Netbox
    $getCluster = (Invoke-RestMethod -Uri $baseUrl/$clusterURL/?limit=1000000 -Headers $headers).results

    # Counter for Host Progress
    $i = 1

    # Loop through each VM Host from vCenter for processing
    foreach ($vmHost in $vmHosts) {
        # Get VM Host Manufacturer and add to Netbox if it doesn't exist
        $manufacturer = Get-Mfg $vmHost.Manufacturer
        # Get VM Host Model and added to Netbox if it doesn't exist
        $deviceType = Get-Model $vmHost.Model $manufacturer

        # Get the Cluster Name for the VM Host
        $vmHostClusterName = $vmHost.Parent

        # Find the Netbox Cluster ID based on the Name found
        foreach ($cluster in $getCluster) {
            if ($cluster.Name -eq $vmHostClusterName) {
                $clusterID = $cluster.Id
            }
        }

        # Create VM Host Details to add/update Netbox
        $vmHostDetail = @{
            manufacturer=$manufacturer
            device_type=$deviceType
            device_role=$deviceRole
            status="active"
            site=$deviceSite
            name=$vmHost.Name
            serial=(get-vmhost $vmHost.Name | Get-EsxCli).hardware.platform.get().SerialNumber
            cluster=$clusterID
        }

        # Convert VM Host Details to JSON
        $vmHostJson = $vmHostDetail | ConvertTo-Json

        # Check of if the VM Host exists in Netbox.  $found = 0 means doesn't exist
        $found = 0
        foreach ($device in $getDevices) {
            if ($device.Name -eq $vmHost.Name) {
                $found = $device.id
            }
        }
    
        # Since the VM Host was found in Netbox, update it
        if ($found-gt 0) {
            $setVMHost = Invoke-RestMethod -Uri $baseUrl/$deviceURL/$found/ -Method Patch -Headers $headers -Body $vmHostJson
        }
        # VM Host wasn't found in Netbox, create it
        else {
            $setVMHost = Invoke-RestMethod -Uri $baseUrl/$deviceURL/ -Method Post -Headers $headers -Body $vmHostJson
        }

        # Add VM Host Network interfaces to Netbox
        Add-HostInterfaces $setVMHost.id $vmHost.Name
        Write-Progress -Id 2 -ParentId 0 -Activity "Processing VM Hosts" -Status "Progress:" -PercentComplete ($i/$vmHosts.count*100)
        $i++
    }
}

function Start-Main {
    <#
    .SYNOPSIS
        Main Function to connect to vCenter and begin processing.
    .DESCRIPTION
        The function turn off SSL Verification for the script.  User will be prompted for vCenter credentials and 
        connect to vCenter to begin processing.  Clusters, Hosts, and VMs will then be evaluated and create or 
        updated in Netbox.  
    #>

    # Ignore Self Signed Certifications
    Approve-SelfSignedCerts

    # Get Credentials for Vcenter
    $creds = Get-Credential -Message "Please enter credentials to logon to vCenter $($vcenterServer)"

    # Connect to VCenter
    try {
        Write-Debug "Connecting to vCenter, please wait..."
        Connect-VIServer -Server $vcenterServer -Credential $creds -ErrorAction Stop | Out-Null
    }
    catch [Exception] {
        Write-Host "Could not conenct to vCenter."
        Exit
    }

    # Main Tasks
    $mainTasks = @("Add-Cluster", "Add-Hosts", "Add-VMs")

    # Count the total number of tasks to complete for progress
    $taskCount = $mainTasks.Count

    Clear-Host
    # Simple Loop of the Main Tasks for Tracking Progress
    for (($taskCounter = 0); ($taskCounter -le $taskCount-1); ($taskCounter++) ) {
        Write-Progress -Id 0 -Activity "Overall Tasks" -CurrentOperation "Task $(($taskCounter+1)) of $($taskCount) | $($mainTasks[$taskCounter])"
        
        #Call Function for task
        & $mainTasks[$taskCounter]
    }
}

Clear-Host

# Import Parameters 
. ".\include\nb-params.ps1"

# Import Shared Modules for processing
Import-Module -Name ".\include\nb-base.psm1"

# Call Main Function
Start-Main
