#!/bin/bash -e

source ../config/vars.cfg
TMPFILE="$(mktemp)" || exit 1
trap "rm -f $TMPFILE" EXIT

if [[ -z "$1" ]]
then
    echo "Pass vpn name as arg."
    exit 0
fi

VPN=$1

if [[ -f "../materials/${VPN}.vpn.${TLD}.pem" ]]; then
    echo "VPN certificate ${VPN} exists."
    echo "Exiting..."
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

exit 0
