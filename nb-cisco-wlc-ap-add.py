from netmiko import ConnectHandler                  # Netmiko
from getpass import getpass                         # For masking password input
from os import system, name                         # For checking OS and Clearing Screen
import os                                           # To grab environment variables
import textfsm                                      # For output parsing
from operator import itemgetter                     # Sort Lists
import pynetbox                                     # Netbox API Module
import urllib3                                      # For Supressing HTTPS warnings
import requests                                     # Requests Module for ignoring SSL Errors

# Environment Specific Variables
baseUrl = "https://172.31.69.174/"
apiKey = os.environ['nb_api_Key']

# Coloring for printing
class bcolors:
    HEADER = '\033[95m'
    OKBLUE = '\033[94m'
    OKCYAN = '\033[96m'
    OKGREEN = '\033[92m'
    WARNING = '\033[93m'
    FAIL = '\033[91m'
    ENDC = '\033[0m'
    BOLD = '\033[1m'
    UNDERLINE = '\033[4m'

# Clear function 
def clear(): 
    # for windows 
    if name == 'nt': 
        _ = system('cls') 
     # for mac and linux(here, os.name is 'posix') 
    else: 
        _ = system('clear') 

def getAPList(ch):
    APSummary = ch.send_command("show ap summary")

    with open('templates/cisco_wlc_ssh_show_ap_summary.textfsm', 'r') as fAPSummary:
        template = textfsm.TextFSM(fAPSummary)

    return template.ParseText(APSummary)

def get_site(nb,site):
    siteDict = nb.dcim.sites.get(name=site)
    siteID = siteDict.id
    return siteID

def get_device_type(nb,model):
    devTypeDict = nb.dcim.device_types.get(model=model)
    deviceID = devTypeDict.id
    return deviceID

def getAPDetail(ch, apName):
    apDetail = ch.send_command(f"show ap config general {apName}")

    stripStart = apDetail.find('LAG Support for AP') - 1

    with open('templates/cisco_wlc_ssh_show_ap_config_general.textfsm', 'r') as fAPDetail:
        template = textfsm.TextFSM(fAPDetail)

    return template.ParseText(apDetail[0:stripStart])

def createAPs(ch, apList, nb):
    for ap in apList:
        apDetail = getAPDetail(ch, ap[1])

        tenant = 1
        devRole = 9
        apSite = get_site(nb, (apDetail[0][1])[0:8])
        apDeviceType = get_device_type(nb, apDetail[0][18])

        devices = nb.dcim.devices.all()

        device_data = {
            "name": apDetail[0][1],
            "status": "active",
            "tenant": tenant,
            "site": apSite,
            "device_role": devRole,
            "device_type": apDeviceType,
            "serial": apDetail[0][21]
        }

        duplicate = 0

        for nbDevices in devices:
            if (nbDevices.name == device_data['name']):
                duplicate = 1

        if (duplicate == 0):
            new_device = nb.dcim.devices.create(device_data)

if __name__ == "__main__":
    # SSL Exclusions
    session = requests.Session()
    session.verify = False
    urllib3.disable_warnings()

    wlc = input("WLC IP/DNS: ")
    user = input("Username: ")
    pwd = getpass("Password: ")

    # Clear the Screen
    clear()

    # Create Netmiko Connection
    device = {
        'device_type': 'cisco_wlc_ssh',
        'host': wlc,
        'username': user,
        'password': pwd,
        'port': 22
    }

    ch = ConnectHandler(**device)

    # Get AP list
    apList = getAPList(ch)

    # Connect to Netbox
    nb = pynetbox.api(baseUrl, token=apiKey)
    nb.http_session = session

    # Create APs in Netbox
    createAPs(ch, apList, nb)