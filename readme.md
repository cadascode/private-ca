**README for Private CA repo**

Setup & Root CA Creation
==============================================================

This uses the tools included in the [CFSSL project](https://github.com/cloudflare/cfssl/) which was [created by Cloudflare](https://blog.cloudflare.com/introducing-cfssl/).

Binaries
--------------------------------------------------------------

You'll need to install at least the `cfssl` and `cfssljson`
binaries for any of the below.

i.e. for Mac OS: 
`brew install cfssl`

Initial Setup
------------------------------------

This is how the PKI content in this repo is initialized.

1. Edit `./config/attributes.json` and set the default certificate attributes to be used

2. Edit `./config/vars.cfg` and set the default values

3. Use the vaules:

       source ./config/vars.cfg

4. Generate Root CA CSR config:

       cat << EOF > ./config/root_ca_csr.json
       {
         "CN": "${ORGNAME} Root CA",
         "key": {
           "algo": "ecdsa",
           "size": 256
         },
         "names": [
		 $(<./config/attributes.json)
         ],
         "ca": {
           "expiry": "43800h"
         }
       }
       EOF

5. Create the ROOT CA:
 
       cfssl gencert -initca ./config/root_ca_csr.json | cfssljson -bare ./materials/root_ca

Intermediate CA Creation
==============================================================

For each intermediate CA, follow the steps below.
*Note:* The intermediate CA for VPN materials must be named 'vpn' using the variable in the next step.

1. Select a name for the Intermediate CA:

       source ./config/vars.cfg ; INT_CA_NAME='admin' 

2. Generate Intermediate CA CSR config:

       cat << EOF > ./config/${INT_CA_NAME}_intermediate_ca_csr.json
       {
         "CN": "${ORGNAME} ${INT_CA_NAME^} Intermediate CA",
         "key": {
           "algo": "ecdsa",
           "size": 256
         },
         "names": [
		 $(<./config/attributes.json)
         ],
         "ca": {
           "expiry": "17500h"
         }
       }
       EOF

3. Create the Intermediate CA:

       cfssl gencert -initca ./config/${INT_CA_NAME}_intermediate_ca_csr.json \
	       | cfssljson -bare ./materials/${INT_CA_NAME}_intermediate_ca

4. Sign the Intermediate CA with the Root CA:

       cfssl sign -ca ./materials/root_ca.pem -ca-key ./materials/root_ca-key.pem \
	       -config ./config/cfssl.json -profile intermediate_ca ./materials/${INT_CA_NAME}_intermediate_ca.csr \
		   | cfssljson -bare ./materials/${INT_CA_NAME}_intermediate_ca

5. Generate OCSP CSR config: **(For non-VPN)**

       cat << EOF > ./config/${INT_CA_NAME}_ocsp_csr.json
	   {
         "CN": "${ORGNAME} ${INT_CA_NAME^} OCSP signer",
         "key": {
            "algo": "ecdsa",
            "size": 256
         },
         "names": [
		 $(<./config/attributes.json)
         ]
       }
       EOF

6. Generate OCSP Signing certificate (ignore the warning about lacking a "hosts" field):  **(For non-VPN)**

       cfssl gencert -ca ./materials/${INT_CA_NAME}_intermediate_ca.pem \
	   -ca-key ./materials/${INT_CA_NAME}_intermediate_ca-key.pem \
	   -config ./config/cfssl.json -profile="ocsp" ./config/${INT_CA_NAME}_ocsp_csr.json \
	   | cfssljson -bare "./materials/${INT_CA_NAME}_ocsp"


Creating PKI materials for a VPN:
===========================================

Choose a name (short, all lowercase) for a new VPN, then follow the steps below.

For an initial VPN server system, you'll want to generate tls-crypt key:

       openvpn --genkey secret /root/pki/<vpnname>-tls-crypt.key

Commit that file to this repo at `./materials/<vpnname>-tls-crypt.key`

1. Change into the scripts directory:

       cd scripts

2. Run the script to create VPN server cert/key:

       ./gen-vpn-server.sh <vpnname>

3. Copy the generated files below to the VPN server:
   * `./materials/root_ca.pem`
   * `./materials/vpn_intermediate_ca.pem`
   * `./materials/<vpnname>.vpn.<tld>.pem`
   * `./materials/<vpnname>.vpn.<tld>-key.pem`
   * `./materials/<vpnname>-tls-crypt.key`

Run the script for each user that will use this VPN:

       ./gen-vpn-client.sh <username> <vpnname>

Creating a web server certificate:
==================================

1. Set the Intermediate CA and hostname:

       INT_CA_NAME='adm' ; HOSTNAME='www.oursite.ex'

2. Generate CSR config:

       cat << EOF > ./config/$(echo ${HOSTNAME}|tr . _)_csr.json
       {
         "CN": "${HOSTNAME}",
         "key": {
           "algo": "ecdsa",
           "size": 256
         },
         "names": [
		 $(<./config/attributes.json)
         ]
       }
       EOF

3. Generate and sign the certificate:

       cfssl gencert -ca ./materials/${INT_CA_NAME}_intermediate_ca.pem \
	   -ca-key ./materials/${INT_CA_NAME}_intermediate_ca-key.pem \
	   -config ./config/cfssl.json -profile="host" -hostname ${HOSTNAME} \
	   ./config/$(echo ${HOSTNAME}|tr . _)_csr.json | cfssljson -bare ./materials/${HOSTNAME}

Creating a client certificate:
==================================

1. Set the Intermediate CA and client name:

       source ./config/vars.cfg ; INT_CA_NAME='adm' ; CLIENTNAME='access-client'

2. Generate CSR config:

       cat << EOF > ./config/$(echo ${CLIENTNAME}|tr - _)_csr.json
       {
         "CN": "${ORGNAME} Client Certificate for access.example.net",
         "key": {
           "algo": "ecdsa",
           "size": 256
         },
         "names": [
		 $(<./config/attributes.json)
         ]
       }
       EOF

3. Generate and sign the certificate (ignore the warning "This certificate lacks a "hosts" field"):

       cfssl gencert -ca ./materials/${INT_CA_NAME}_intermediate_ca.pem \
	   -ca-key ./materials/${INT_CA_NAME}_intermediate_ca-key.pem \
	   -config ./config/cfssl.json -profile="client" \
	   ./config/$(echo ${CLIENTNAME}|tr - _)_csr.json | cfssljson -bare ./materials/${CLIENTNAME}

Creating a PKCS#12 file to distribute materials
===========================================

*Note:* The legacy option is needed below because some clients (MacOS) don't like the newer format.

1. Set the Intermediate CA and client name:

       source ./config/vars.cfg ; CLIENTNAME='access-client'

2. Create a bundle containing the CAs to include:

       cat ./materials/adm_intermediate_ca.pem ./materials/dev_intermediate_ca.pem \
	   ./materials/stg_intermediate_ca.pem ./materials/prd_intermediate_ca.pem \
	   ./materials/root_ca.pem > /tmp/bundle.pem
	   
3. Create the PKCS#12 file with the client key/cert and the bundle (you will need to specify a password):

       openssl pkcs12 -export -legacy -out ./materials/${ORGNAME}-bundle.pfx \
	   -inkey ./materials/${CLIENTNAME}-key.pem -in ./materials/${CLIENTNAME}.pem -certfile /tmp/bundle.pem

4. To check the file, you can verify with the command below (password must be entered 3 times):

       openssl pkcs12 -info -legacy -in ./materials/${ORGNAME}-bundle.pfx
