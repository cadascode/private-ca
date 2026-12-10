#!/bin/bash -e

source ../config/vars.cfg
TMPFILE="$(mktemp)" || exit 1
trap "rm -f $TMPFILE" EXIT

if [[ -z "$2" ]]
then
    echo "Pass user/interconnect name and vpn name as args."
    exit 0
fi

USER=$1
VPN=$2

ATTRIBUTES=$(<../config/attributes.json)

if [[ -f "../materials/${USER}.${VPN}.vpn.${TLD}.pem" ]]; then
    echo "VPN certificate ${USER}.${VPN}.vpn.${TLD} already exists."
else
    cat <<EOF > $TMPFILE
    {
      "cn": "${USER}.${VPN}.vpn.${TLD}",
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
	  -config=../config/cfssl.json \
	  -profile="vpnclient" -hostname="${USER}.${VPN}.vpn.${TLD}" \
	  ${TMPFILE} | cfssljson -bare "../materials/${USER}.${VPN}.vpn.${TLD}"
    echo "Created ${USER}.${VPN}.vpn.${TLD} materials"
fi

exit 0
