#!/bin/bash -e

source ../config/vars.cfg
TMPFILE="$(mktemp)" || exit 1
trap "rm -f $TMPFILE" EXIT

if [[ -z "$2" ]]
then
    echo "Pass username and vpn name as args."
    exit 0
fi

USER=$1
VPN=$2

ATTRIBUTES=$(<../config/attributes.json)
LINE=$(echo ${ATTRIBUTES//\"}|sed 's/: /=/g'|sed 's/{ /"/'|sed 's/ }/, CN=/')
X509SUBJECT="${LINE}${VPN}.vpn.${TLD}\""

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
fi

SECRETS=$(gcloud secrets list 2>/dev/null|tail -n+2|awk '{print $1}'|xargs)

if [[ ${SECRETS} == *"vpn-${VPN}-${USER}-pem"* ]]
then
    echo "Existing secret found for ${USER} PEM on ${VPN} vpn"
else
    gcloud secrets create vpn-${VPN}-${USER}-pem --data-file=../materials/${USER}.${VPN}.vpn.${TLD}.pem
fi

if [[ ${SECRETS} == *"vpn-${VPN}-${USER}-key"* ]]
then
    echo "Existing secret found for ${USER} KEY on ${VPN} vpn"
else
    gcloud secrets create vpn-${VPN}-${USER}-key --data-file=../materials/${USER}.${VPN}.vpn.${TLD}-key.pem
fi

exit 0
