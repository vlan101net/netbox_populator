#!/usr/bin/env python3

# Import Modules
import meraki        # Meraki Python Module
import json          # JSON Parsing
import sys           # System commands
import os            # OS Commands
import pynetbox      # Netbox Python Module
import urllib3       # URLLIB3 for Warning Supression

def get_orgs(dashboard):
    # Get Organizations
    try:
        orgs = dashboard.organizations.getOrganizations()   
    except:
        print("\nERROR GETTING ORGANIZATIONS - VERIFY API KEY IS CORRECT\n")
        sys.exit()

    # Sort Organization List
    orgs = sorted(orgs, key=lambda d: d['name'])

    return orgs

def get_tenants(nb):
    # Get all site groups to avoid duplication
    tenants = nb.tenancy.tenants.all()

    return tenants

def create_tenants(nb,orgs):
    tenantSlugs = []     # Empty list to store existing Org IDs

    tenants = nb.tenancy.tenants.all()

    for tenant in tenants:
        tenantSlugs.append(dict(tenant).get('slug'))

    # Create Tenant Based on Organizations
    for org in orgs:
        if org.get('id') not in tenantSlugs:
            newTenant = nb.tenancy.tenants.create(name=org.get('name'),slug=org.get('id'))

def create_sites(nb,dashboard,orgs):
    siteSlugs = []      # Empty list to store existing Site IDs
    tenantList = []     # Empty list to store existing Org IDs

    sites = nb.dcim.sites.all()     # Get all existing sites in Netbox

    # Get Slugs (Meraki Network IDs) for Sites in Netbox
    for site in sites:
        siteSlugs.append(dict(site).get('slug'))

    # Get Slugs (Meraki ORG IDs) for Tenants in Netbox
    tenants = nb.tenancy.tenants.all()
    for tenant in tenants:
        tenantDict = {
            "id": dict(tenant).get('id'),
            "slug": dict(tenant).get('slug'),
            "name": dict(tenant).get('name')
        }
        tenantList.append(tenantDict)

    # Get all Sites in each org and create if they don't exist
    for org in orgs:
        try:
            sites = dashboard.organizations.getOrganizationNetworks(org.get('id'), total_pages='all')
        except Exception as e:
            # Handle any other unexpected errors
            print(f"An unexpected error occurred: {e}")
        else:
            # Executes if no exception occurred in the try block
            key = 'slug'
            value = org.get('id')
            tenantId = list(filter(lambda dictionary: key in dictionary and dictionary[key] == value, tenantList))
            
            for site in sites:
                if site.get('id') not in siteSlugs:
                    siteName = f"{site.get('name')} | {tenantId[0].get('name')}"[:100]
                    createSite = nb.dcim.sites.create(name=siteName,slug=site.get('id'))
                    createSite.tenant = tenantId[0].get('id')
                    createSite.save()

def deviceModelCheck(nb,model):
    manufacturer = nb.dcim.manufacturers.get(name='Meraki').id
    
    found = 0
    deviceModels =  nb.dcim.device_types.all()
    for deviceModel in deviceModels:
        if model == str(deviceModel):
            found = 1
        
    if found == 0:
        newModel = nb.dcim.device_types.create(model=model,slug=model,manufacturer=manufacturer)

def getDeviceRole(nb,model):
    if model.startswith("MR") or model.startswith("CW"):
        role = nb.dcim.device_roles.get(name='Access Point').id
    elif model.startswith("MX") or model.startswith("VMX") or model.startswith("Z3"):
        role = nb.dcim.device_roles.get(name='Firewall').id
    elif model.startswith("MS") or model.startswith("C9200") or model.startswith("C9300"):
        role = nb.dcim.device_roles.get(name='Switch').id
    elif model.startswith("MT"):
        role = nb.dcim.device_roles.get(name='Environmental Monitor').id
    elif model.startswith(""):
        role = nb.dcim.device_roles.get(name='Security Camera').id
    else:
        role = nb.dcim.device_roles.get(name='Unknown').id

    return role

def create_devices(nb,dashboard,orgs):
    siteList = []      # Empty list to store existing Site IDs
    tenantList = []     # Empty list to store existing Org IDs

    # Get Slugs (Meraki Network IDs) for Sites in Netbox
    sites = nb.dcim.sites.all()
    for site in sites:
        siteDict = {
            "id": dict(site).get('id'),
            "slug": dict(site).get('slug'),
            "name": dict(site).get('name')
        }
        siteList.append(siteDict)

    # Get Slugs (Meraki ORG IDs) for Tenants in Netbox
    tenants = nb.tenancy.tenants.all()
    for tenant in tenants:
        tenantDict = {
            "id": dict(tenant).get('id'),
            "slug": dict(tenant).get('slug'),
            "name": dict(tenant).get('name')
        }
        tenantList.append(tenantDict)

    for org in orgs:
        try:
            sites = dashboard.organizations.getOrganizationNetworks(org.get('id'), total_pages='all')
        except Exception as e:
            # Handle any other unexpected errors
            print(f"An unexpected error occurred: {e}")
        else:
            for site in sites:
                devices = dashboard.networks.getNetworkDevices(site.get('id'))

                for device in devices:
                    deviceModelCheck(nb,device.get('model'))
                    deviceDetail = {
                        "name": device.get('name'),
                        "role": getDeviceRole(nb,device.get('model')),
                        "type": nb.dcim.device_types.get(slug=device.get('model')).id,
                        "site": nb.dcim.sites.get(slug=site.get('id')).id,
                        "tenant": nb.tenancy.tenants.get(slug=site.get('organizationId')).id,
                        "serial": device.get('serial'),
                    }
                    exists = nb.dcim.devices.count(site=nb.dcim.sites.get(slug=site.get('id')).slug,name=deviceDetail["name"])
                    if exists == 0:
                        newDevice = nb.dcim.devices.create(name=deviceDetail["name"],role=deviceDetail["role"],device_type=deviceDetail["type"],site=deviceDetail["site"],status='active',tenant=deviceDetail["tenant"],serial=deviceDetail["serial"])

def main():
    urllib3.disable_warnings()
    meraki_api_key = input("Meraki API Key: ")   # Get API Key
    nb_api_key = input("Netbox API Key: ")       # Get API Key
    dashboard = meraki.DashboardAPI(meraki_api_key, print_console=False, output_log=False, suppress_logging=True)   # Connect to Meraki Dashboard
    nb = pynetbox.api('https://172.31.69.174', token=nb_api_key)
    nb.http_session.verify = False          # Disable SSL Validation

    orgs = get_orgs(dashboard)           # Get Organizations from Meraki
    
    create_tenants(nb,orgs)      # Create Tenants in Netbox
    
    create_sites(nb,dashboard,orgs)      # Create Sites

    create_devices(nb,dashboard,orgs)    # Create Devices

if __name__ == '__main__':
    main()
