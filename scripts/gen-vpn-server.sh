#!/bin/bash -e

source ../config/vars.cfg
TMPFILE="$(mktemp)" || exit 1
trap "rm -f $TMPFILE" EXIT
BUNDLE="$(mktemp)" || exit 1
trap "rm -f $BUNDLE" EXIT

if [[ -z "$1" ]]
then
    echo "Pass vpn name as arg."
    exit 0
fi

VPN=$1

if [[ -f "../materials/${VPN}.vpn.${TLD}.pem" ]]; then
    echo "VPN certificate ${VPN} already exists."
else
    cat <<EOF > $TMPFILE
    {
      "cn": "${VPN}.vpn.${TLD}",
      "key": {
        "algo": "ecdsa",
        "size": 256
      },
      "names": [
	 $(<../config/attributes.json)
      ]
    }
EOF

    cfssl gencert -ca=../materials/vpn_intermediate_ca.pem \
	  -ca-key=../materials/vpn_intermediate_ca-key.pem \
	  -config=../config/cfssl.json -profile="vpnserver" \
	  -hostname="${VPN}.vpn.${TLD}" ${TMPFILE} \
	  | cfssljson -bare "../materials/${VPN}.vpn.${TLD}"
    echo "Created ${VPN}.vpn.${TLD} materials."
fi

VPNPEM=../materials/${VPN}.vpn.${TLD}.pem
VPNKEY=../materials/${VPN}.vpn.${TLD}-key.pem
TLSKEY=../materials/${VPN}-tls-crypt.key
ROOTCA=../materials/root_ca.pem
INTCA=../materials/vpn_intermediate_ca.pem

if [[ ! -f ${TLSKEY} ]]; then
    echo "TLS key does not exist at ${TLSKEY}"
    exit
fi

if [[ ! -f ${ROOTCA} ]]; then
    echo "Root CA pem does not exist at ${ROOTCA}"
    exit
fi

if [[ ! -f ${INTCA} ]]; then
    echo "Intermediate CA pem does not exist at ${INTCA}"
    exit
fi

(
cat <<EOF
$(<${ROOTCA})
$(<${INTCA})
EOF
) > ${BUNDLE}

SECRETS=$(gcloud secrets list 2>/dev/null|tail -n+2|awk '{print $1}'|xargs)

if [[ ${SECRETS} == *"vpn-ca-bundle"* ]]
then
    echo "Existing secret found for CA bundle"
else
    gcloud secrets create vpn-ca-bundle --data-file=${BUNDLE}
fi

if [[ ${SECRETS} == *"vpn-${VPN}-server-key"* ]]
then
    echo "Existing secret found for server KEY on ${VPN} vpn"
else
    gcloud secrets create vpn-${VPN}-server-key --data-file=${VPNKEY}
fi

if [[ ${SECRETS} == *"vpn-${VPN}-server-pem"* ]]
then
    echo "Existing secret found for server PEM on ${VPN} vpn"
else
    gcloud secrets create vpn-${VPN}-server-pem --data-file=${VPNPEM}
fi

if [[ ${SECRETS} == *"vpn-${VPN}-tls-key"* ]]
then
    echo "Existing secret found for TLS KEY on ${VPN} vpn"
else
    gcloud secrets create vpn-${VPN}-tls-key --data-file=${TLSKEY}
fi

exit 0
