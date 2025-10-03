# Ignore Certificate Errors Function
function Approve-SelfSignedCerts {
    <#
    .SYNOPSIS
        Ignores Invalid Certificates when connecting to SSL servers
    .DESCRIPTION
        The Approve-SelfSignedCerts function will set a temporary policy to ignore SSL errors due
        to untrusted certificates.  This will only affect commands as the script is run.
    #>
    add-type -TypeDefinition  @"
        using System.Net;
        using System.Security.Cryptography.X509Certificates;
        public class TrustAllCertsPolicy : ICertificatePolicy {
            public bool CheckValidationResult(
                ServicePoint srvPoint, X509Certificate certificate,
                WebRequest request, int certificateProblem) {
                return true;
            }
        }
"@
    [System.Net.ServicePointManager]::CertificatePolicy = New-Object TrustAllCertsPolicy
}

# Function to Convert Subnet Mask to CIDR Notation
function Format-IpAddressToMaskLength([string] $dottedIpAddressString) {
    <#
    .SYNOPSIS
        Converts a subnet mask to CIDR notation
    .DESCRIPTION
        The Format-IpAddressToMaskLength function will accept a subnet mask and conver it to CIDR 
        notation.  i.e. 255.255.255.0 becomes 24
    #>
    $result = 0; 
    # ensure we have a valid IP address
    [IPAddress] $ip = $dottedIpAddressString;
    $octets = $ip.IPAddressToString.Split('.');
    foreach($octet in $octets)
    {
      while(0 -ne $octet) 
      {
        $octet = ($octet -shl 1) -band [byte]::MaxValue
        $result++; 
      }
    }
    return $result;
}