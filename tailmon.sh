#!/bin/sh
#
# TAILMON — Copyright (C) Viktor Jaep
# Licensed under GPLv3 with additional terms: see NOTICE.md and TRADEMARK.md. The name "TAILMON" or variations thereof
# may not be used for modified or forked versions of this software.
#
# TAILMON (TAILMON.SH) is an all-in-one script that is optimized to install, maintain and monitor a Tailscale service and
# connection from your Asus-Merlin FW router. It provides the basic steps needed to install and implement a successful
# connection to your tailnet. It allows for 2 different modes of operation: Kernel and Userspace modes. Depending on your
# needs, you can also enable exit node and subnet route advertisements. Separately, TAILMON functions as a Tailscale
# monitor application that will sit in the background (using the -screen utility), and will restart the Tailscale service
# should it happen to go down. Many thanks to: @jksmurf, @ColinTaylor, @Aiadi, and @kuki68ster for all their help, input
# and original testing of this script!
#
# Last Modified: 2027-Jan-01
######################################################################################

#Preferred standard router binaries path
export PATH="/sbin:/bin:/usr/sbin:/usr/bin:$PATH"
unset LD_LIBRARY_PATH

# Added by Martinski W. [2026-Apr-13]
[ "$HOME" != "/root" ] && export HOME="/root"
export SCREENDIR="${HOME}/.screen"

#Static Variables - please do not change
version="1.4.7"
beta=1                                                               # Beta indicator on/off
track=0                                                              # Stable (0) / Beta (1) Track subscription
apppath="/jffs/scripts/tailmon.sh"                                   # Static path to the app
config="/jffs/addons/tailmon.d/tailmon.cfg"                          # Static path to the config file
dlverpath="/jffs/addons/tailmon.d/version.txt"                       # Static path to the version file
bverpath="/jffs/addons/tailmon.d/beta.txt"                           # Static path to the beta version file
logfile="/jffs/addons/tailmon.d/tailmon.log"                         # Static path to the log
tmemails="/jffs/addons/tailmon.d/tmemails.txt"                       # Static path to email rate limit file
homeurl="https://github.com/ViktorJp/TAILMON"                        # Official source of TAILMON
routerboot=0                                                         # Tracking router reboot notifications
tsinstalled=0
keepalive=0
timerloop=60
logsize=2000
autostart=0
schedule=0                                                           # Scheduler enable y/n
schedulehrs=1                                                        # Scheduler hours
schedulemin=0                                                        # Scheduler mins
updatetm=0                                                           # Autoupdate TAILMON Script
updatets=0                                                           # Autoupdate Tailscale Binaries
amtmemailsuccess=0
amtmemailfailure=0
ratelimit=0                                                          # Rate limiting number of emails/houre
exitnode=0
advroutes=1
accroutes=0
sshenable=0
tsresetup=0                                                          # A setting was changed, so the next tailscale up needs --reset
persistentsettings=0
tsoperatingmode="Userspace"
precmd=""
args="--tun=userspace-networking --state=/opt/var/tailscaled.state --statedir=/opt/var/lib/tailscale"
preargs="nohup"
routes="$(nvram get lan_ipaddr | cut -d"." -f1-3).0/24"
customcmdline=""
tsretrywait=0                                                      # Keep-alive just restarted Tailscale, so the timer runs before the next try
tsdownmailed=0                                                     # The current Tailscale outage has been emailed
s06left="none"                                                     # Service settings that the last drift repair couldn't get right
selfsigbackup="/jffs/addons/tailmon.d/tailmon.sh.verified"         # Last copy of this script that passed its signature check
selfsigalerted="/jffs/addons/tailmon.d/selfsig_alerted.txt"        # Copies that were already emailed about
selfsigstate=""                                                    # This copy's signature: ok, invalid, unsigned, unchecked, no key or missing
selfsighash=""                                                     # The copy of the script that selfsigstate is about
selfsigrestart=0                                                   # An altered script was replaced, so restart into the verified copy
inmonitor=0                                                        # The monitoring loop is running
logtrimtime=0                                                      # When the monitoring loop last trimmed the log
statusflag=""                                                      # --verbose, when this Tailscale version has it for its status
statusflagver=""                                                   # The Tailscale version that statusflag is about
progresspromptactive=0                                             # Tracks the monitoring prompt line
laststatustext=""                                                  # Last status text drawn on the prompt line
lastinputtext=""                                                   # Last input hint text drawn on the prompt line

#AMTM Email Notification Variables
readonly scriptFileName="${0##*/}"
readonly scriptFileNTag="${scriptFileName%.*}"
readonly CEM_LIB_TAG="master"
readonly CEM_LIB_URL="https://raw.githubusercontent.com/Martinski4GitHub/CustomMiscUtils/${CEM_LIB_TAG}/EMail"
readonly CUSTOM_EMAIL_LIBDir="/jffs/addons/shared-libs"
readonly CUSTOM_EMAIL_LIBName="CustomEMailFunctions.lib.sh"
readonly CUSTOM_EMAIL_LIBFile="${CUSTOM_EMAIL_LIBDir}/$CUSTOM_EMAIL_LIBName"

# Color variables
CBlack="\e[1;30m"
InvBlack="\e[1;40m"
CRed="\e[1;31m"
InvRed="\e[1;41m"
CGreen="\e[1;32m"
InvGreen="\e[1;42m"
CDkGray="\e[1;90m"
InvDkGray="\e[1;100m"
InvLtGray="\e[1;47m"
CYellow="\e[1;33m"
InvYellow="\e[1;43m"
CBlue="\e[1;34m"
InvBlue="\e[1;44m"
CMagenta="\e[1;35m"
CCyan="\e[1;36m"
InvCyan="\e[1;46m"
CWhite="\e[1;37m"
InvWhite="\e[1;107m"
CClear="\e[0m"

# To support automatic script updates from AMTM #
doScriptUpdateFromAMTM=true

# -------------------------------------------------------------------------------------------------------------------------
# FUNCTIONS BEGIN
# -------------------------------------------------------------------------------------------------------------------------

# ===== Release signature: public key (added by SIGMON v1.5.2) =====
# releasepubkeys prints this script's release public key(s); SIGMON keeps the lines between the two TAILMONKEYS lines current

releasepubkeys()
{
  cat <<'TAILMONKEYS'
-----BEGIN PUBLIC KEY-----
MHYwEAYHKoZIzj0CAQYFK4EEACIDYgAEX6RnCKn+9zvzU0uPgGtGS3ljUIoFvd4J
rj50ziVB5vazMzOoNWL9eQnM+TjmLtY7phWjSGaL7Xgw6FYD/1tRVLwnBb+ePx1k
s9EjdsnuaV0MHSzYmw+HNmjlZ+mL5tub
-----END PUBLIC KEY-----
-----BEGIN PUBLIC KEY-----
MIIKMjALBglghkgBZQMEAxMDggohAF3llC7fDBGuujMdvOYFKszv8S9xQireBGin
RVpBynM9bRVO7qRxAcpWKeumvTxow8frdctkNwz1CdKwRdKB8iFATVlmlpSjXMSw
s3cvVF3IO7wbJbrxvoDziOPMRqYbuS6s4oukBaurRnD2l2hV7PR04XS1e5z6ujtt
udP5vWbvX40xbNgxrHjr6rPcHgtZhwoABhF9yI9hkJicQ0pCZ5trxmFhG/0kdU4f
+FONvhsqA6G4c60d0AqoD/k0rVhPPikwsaGjqlvz3OOZeIFPuu/O3CE3EVdYgz6F
ToITLykE7cQWAJd4yP+e3+xREZxlJFv2vr9ih6bU1F8z17hH5CF00P/eo+pSu/P8
ku3Y/W+llLpTpbKGQ0mb8pIKSa5ZZBd6DLVjmqUvapCM+aT3OIxAFOl5Q8xyVxdP
t8DAOfJnbcNToDRhEduQYS66zHIMvFtgK+8KdfIX1qEWzDUZMVnsFDSL8UwRJalu
3PTEXEy0Rr1bnTxS1GtcIEBfQIVIlowXEWb2wZ/7dicAYRgtk2qoP12NC/d+nRhq
dST78Xzo11eOUaMh/WtQeC7TtA0uNo78HWln1XBM6L/gMs7gtPZ4dDgiS7E6VVF8
uzMUlytaU86OqWdMZfVwHrHeK5WijTITesr2EA7hlAXaFKfTucoH1gapDLzOQaC9
S7DsMrJMKonQ5i4Vs3CCuLf/DQUlBQbMjxF5NgJa2FIdpw1VI/xykAC6WXmCZLgn
lpDrZ+wM0Oi2Dnie6d55SkYFwdnhk71uMzG9IDVPOboa4hc5ypYkR9AIxnpYiFvG
6oyA6k+W/jAN/F4bh+rjygyRoQYoNUI5yI8vrE+4N+fVOgnrtPCVoGkRKNuvND7N
KG7r+k3izgBWZxB3vsYv+u1+w6tv/IVJMmJHWlNvZomsLgCQIlS600DWLGGXAPYN
AeLAhCwf2O68li5/hcan7Bi4qulmZLOUFtoBk2Xs4Dm+8AkD7EV+GGjEk5fhuhSZ
E2swmyU3GyEi/QK80TBVzc4JLsvU6/xRyoLeLeb6W5IkiSSjFCuM6+u9iOltFYpA
MwCJ6LDpDP+RUQMxjART7o5oSdORxsX+ctdOfoBK5jmTUDkmX5QXIlB9u1+Bkya/
ROJC21AEAEiE4OQCOkwTs0xz2KvV18U5KDqg1IPVNoBsjvIcK1UU4ikJ58tkLHvd
PDO3UyBXmnMbY5dT6RVH/58aR/27HTlE/wWfTGbNXC4SfnFUo0Z/iL/k3szfWCJ+
DmwuaP9eH32XC/johTU3/gR44YhO9I803QGulIHehvGQI51S/pboeVYkJ8vSBt3q
6hDFMS8mHLEcklhmeZXB8oxZiXNwNz6/jS0IWWaaODxAh8R0cdX8Mq1i8uTlHFTA
20PMraeSrQD5DoC5g5oZkppizjVImBa1wn1ejS/MmI2Rd2jpaaC6l2+kEDwPN+fh
MsBqSuFFD8v7OQTqcKTeu5kPCWuwdL7yB142RPNJFjMsVeGRNooWOFQmYTen5ZbS
K9vfebUqm9nU2nN+aovXAjqFZ1zhk+/J5WlwSmKdn1xNwctESSI7jdRtoWhQHfKC
HFgjqfRJrdw7xRpKH8EihfkSpZkXbPpZNOSsXVXLL+lfzh34sok1F7qBLXYJR7Lq
ehKUl8szMDNRh1g4xijAX1haBUeBON9NWrtSEP6467DHC5HaF9qmtR+t+TbZxqBO
BQrSzH1DKkJv/mNutdGClgfLAoGDMVzKvhDbZrvRo9dlIf8v311SKRyIGBXf1byr
WfFELgnG0K+bp45HVkouEqOKtOcp0FS/zzfCiwicT487cRn+hGBUbVxiWIIIVPfz
KX/tYv9v3XMRk+F5aLUnOibsrBkUXLETz0lWai3phEGUoLNxHeiujRkP8MxUPh8I
YFfe10hYG7eTAwxHCBk7D8vfXa/s/nc59/XaZN7xXcX1jOn5d95REsjVvkbw62pr
853R2Cc0+nQybSes51fhdquA/SddOsLTNNt2w9XY7/bztJszQZaRjdOsszspVtlL
jORRJI8JSNJd70ZvG4l69bfcKaagxFSf0SZ4jFqA9iVXcwDGf9E5SBky6MJnvllV
fX6lIWxdFHZoUnfhMQTqKJg89tUBkkYRrKSPx1ARJnKCEtNWDcpOjNmoLrnaO9yK
M4+G7ctbgMgftsZSI3fqUpUPLWysD0AzCusleYHY8oNXW0DyjilxNXVxQucOuxwZ
O7ESIs9whHTPkdc1k8Q3dl2mxgJSkC7vlgoD5tSkviKHqsd1CvX8g7su4QWHaJK+
fxMy6u0bNT+dsGnOukLeFUpVwHjPpVdSBWvV+/FT1FnD+E9Ikwg9vqhdUpx25IBW
JrlE5nOQj4oaX7ifQivDQbk8WY1Vx3JwS9v//BDxw762YhXqIi6rZY9M4MgWIUW0
2jPsxxsd7JJFLKeltL/x3tri8WXeATtiuscgVjP4imoANOtKoU7hQIWirsZQgOau
AkWRZ8UN0CoqBqxNEU7R8hJDFtdxa7nYo8ph4Bx54j3fnsSWFGMlW7CV42I3dIQE
uECbygrDoBGJOab/5tXl9aRHGujhMBBVEH65lYm+byPeb9M6Uqjj309HiiFZBiop
oq5QK/EcUhTCLLSsU/M8yQuotKrJKCKvnQmNx74piSefBxxo2nODOeche7ASOJF3
zIj+tEih5d3PE1XGzUlojkjvun8kSYojG5HYvPxPK/aQ5RxZtXTjo/GINng50NwX
LeVM+YnD8MFtFPFtpReREsxXXWc65cpmev8hqsesTtObNEdVFdFbF58zugHS3AaZ
nUbmaq/ooJHpHoPbvpes6MKfVNRW1gyLPEJNabpnFM36PeAzas/q65Fc2aejir2l
TtN3wHaV3Fyx5Jcf2ZCLceacPnF4OWg/2PKXwr1+pr+oBtCLx4L4MbQJEC9YQWm1
s/jDsijA8W8xjPBH8qn8qX4SiHtgHLpfwxC2IpCmBuaI9nufXrNgWy4F9lACp+g3
1R6AR5ZicTjlLErqErSWEoH9BXx3mQ65USse9h5naM7B/TCnYmcp2HClafhbYuwI
HmBonuW6Kop/xrEvfHxdQhfTeEOd1PVNoeYmhTzm5QnCKg7E/23gCvyd8MDQpwLD
vdap9QBG7FuStG0RfJEv6eH3lROmaZFaxNrqIgKnsmzjzHwAVmpkTh+Ta1mFpy+2
GJooDblW/WqTBDmBnP3/m1kxjYmD4nm3J+rNsKu1Ksvs5Rix/mlyQCvkykNwK2X6
lIYbFsZjPSb5lUTxfIs7CHz5dd3NRhswcABUbOBuBeZcXc8iKZzmhqOFoxebuAvZ
ziHA7gbZDb/YOMYN41HKPqXcAW0nxvoxFCj++1nitsIOcZfuOUKl53BjRtGFh1zE
zYWK9SU4g0eaFG+1NOjCo/kaTBG2v8UNA/PWYOcVg7YSb9Pm1CKyLCa2ykRaqFua
lr/jNY/SUSHy4RbDA6I3yzq0OQowOA==
-----END PUBLIC KEY-----
TAILMONKEYS
}

# ===== Release signature: update check (added by SIGMON v1.5.2) =====
# releasesigverify <file> sh|asp [key file] [name] checks a downloaded copy: 0 genuine, 1 altered or signed as another file, 2 can't check here, 3 unsigned, 4 no key; install an update only on 0

relsigopensslpaths="/usr/sbin/openssl /usr/bin/openssl /opt/bin/openssl"  # where to look for openssl (any version checks ECDSA and RSA-PSS; one with ML-DSA/SLH-DSA, 3.5+, is preferred)

# -------------------------------------------------------------------------------------------------------------------------
# relsigopenssl prints the first openssl found for the release signature check

relsigopenssl()
{
  local b
  for b in $relsigopensslpaths; do
    [ -x "$b" ] && { echo "$b"; return 0; }
  done
  return 1
}

# -------------------------------------------------------------------------------------------------------------------------
# releasesigverify $1=file $2=sh|asp [$3=key file] [$4=file name it must be signed as] returns 0 valid, 1 not valid, 2 can't check here, 3 no signature, 4 no key; a post-quantum key is required to match where openssl can read it

releasesigverify()
{
  local f="$1" t="$2" keys="$3" want="$4" o b n e last start d="/tmp/relsig.$$" i k kind tag kt txt dg po rc=1 h=0 clok=0 pqt=0 pb ps ok=1 hd
  relsigfp=""; relsigpqfp=""; relsigpq=0; relsigpqkind=""; relsigsigned=""; relsigerr=""; relsigfile=""; relsigproject=""
  rm -rf "$d"
  mkdir -p "$d" || { relsigerr="could not create $d"; return 1; }
  if [ -z "$keys" ]; then keys="$d/keys"; releasepubkeys > "$keys"; fi
  grep -q '^-----BEGIN PUBLIC KEY-----$' "$keys" 2>/dev/null || { relsigerr="this copy holds no release key"; rm -rf "$d"; return 4; }
  case "$t" in asp|htm|html) h=1 ;; esac
  n="$(grep -n '^#-----BEGIN SIGNATURE-----$' "$f" 2>/dev/null | head -n 1 | cut -d: -f1)"
  last="$(grep -c '' "$f" 2>/dev/null)"
  if [ -n "$n" ]; then e=$((n - 1 - h)); else e="${last:-0}"; fi
  if [ "$h" -eq 1 ] && [ "$e" -ge 1 ]; then [ "$(sed -n "${e}p" "$f")" = "-->" ] && e=$((e - 1)) || e=0; fi
  tag=""; [ "$e" -ge 1 ] && tag="$(sed -n "${e}p" "$f" | sed -n 's/^#-----END \([A-Za-z0-9-]*\) SIGNATURE-----$/\1/p')"
  [ -n "$n" ] || [ -n "$tag" ] || { relsigerr="it has no release signature"; rm -rf "$d"; return 3; }
  o="$(relsigopenssl)" || { relsigerr="no openssl here can check it"; rm -rf "$d"; return 2; }
  for b in $relsigopensslpaths; do
    [ -x "$b" ] && "$b" list -signature-algorithms 2>/dev/null | grep -qF -- "${tag:-ML-DSA-}" && { o="$b"; break; }
  done
  relsigerr="its signature block is damaged or followed by other content"
  : > "$d/body"
  if [ -n "$n" ]; then
    start=$((n - h)); ok=0
    if [ "$start" -ge 1 ]; then
      head -n "$((start - 1))" "$f" > "$d/body"
      tail -n "+$start" "$f" > "$d/block"
      if [ "$h" -eq 1 ]; then [ "$(head -n 1 "$d/block")" = "<!--" ] && [ "$(tail -n 1 "$d/block")" = "-->" ] && sed '1d;$d' "$d/block" > "$d/inner"; else cp "$d/block" "$d/inner"; fi
      if [ -s "$d/inner" ] && ! grep -qv '^#' "$d/inner" && [ "$(tail -n 1 "$d/inner")" = "#-----END SIGNATURE-----" ] && cat "$d/body" "$d/block" | cmp -s - "$f"; then
        sed '1d;$d;s/^#//' "$d/inner" | "$o" base64 -d > "$d/sig" 2>/dev/null
        [ -s "$d/sig" ] && ok=1
      fi
    fi
  fi
  cp "$d/body" "$d/pqbody"
  if [ "$ok" -eq 1 ] && [ -n "$tag" ]; then
    ok=0
    pb="$(head -n "$e" "$f" | grep -n "^#-----BEGIN $tag SIGNATURE-----\$" | tail -n 1 | cut -d: -f1)"
    ps="${pb:-0}"
    if [ "$h" -eq 1 ]; then [ "$ps" -gt 1 ] && [ "$(sed -n "$((ps - 1))p" "$f")" = "<!--" ] && ps=$((ps - 1)) || ps=0; fi
    if [ "$ps" -ge 1 ] && ! sed -n "${pb},${e}p" "$f" | grep -qv '^#'; then
      head -n "$((ps - 1))" "$f" > "$d/pqbody"
      sed -n "$((pb + 1)),$((e - 1))p" "$f" | sed 's/^#//' | "$o" base64 -d > "$d/pqsig" 2>/dev/null
      [ -s "$d/pqsig" ] && ok=1
    fi
  fi
  if [ "$ok" -eq 1 ]; then
    awk -v d="$d" '/^-----BEGIN PUBLIC KEY-----$/ { c++ } c { print > (d "/k" c) }' "$keys"
    relsigerr="its signature does not match: it was changed after signing, or was not signed with the release key"
    for i in 1 2 3 4 5 6 7 8; do
      k="$d/k$i"
      [ -s "$k" ] || break
      txt="$("$o" pkey -pubin -in "$k" -text -noout 2>/dev/null)" || continue
      case "$txt" in
        ML-DSA-*|SLH-DSA-*) kind=pq; kt="${txt%% *}" ;;
        *Modulus*) kind=rsa ;;
        *P-384*|*secp384r1*) kind=p384 ;;
        *P-521*|*secp521r1*) kind=p521 ;;
        *) kind=ec ;;
      esac
      if [ "$kind" = "pq" ]; then
        pqt=1
        if [ "$relsigpq" != "1" ] && [ "$kt" = "$tag" ] && [ -s "$d/pqsig" ] && "$o" pkeyutl -verify -pubin -inkey "$k" -rawin -in "$d/pqbody" -sigfile "$d/pqsig" >/dev/null 2>&1; then
          relsigpq=1; relsigpqkind="$kt"
          relsigpqfp="$("$o" pkey -pubin -in "$k" -outform DER 2>/dev/null | "$o" dgst -sha256 2>/dev/null | tr -d '\r' | sed 's/.*= *//')"
        fi
        continue
      fi
      [ "$clok" -eq 1 ] || [ ! -s "$d/sig" ] && continue
      dg="sha256"; po=""
      [ "$kind" = "p384" ] && dg="sha384"
      [ "$kind" = "p521" ] && dg="sha512"
      [ "$kind" = "rsa" ] && po="-sigopt rsa_padding_mode:pss -sigopt rsa_pss_saltlen:32"
      if "$o" dgst -"$dg" -verify "$k" $po -signature "$d/sig" "$d/body" >/dev/null 2>&1; then
        clok=1
        relsigfp="$("$o" pkey -pubin -in "$k" -outform DER 2>/dev/null | "$o" dgst -sha256 2>/dev/null | tr -d '\r' | sed 's/.*= *//')"
      fi
    done
    if [ -n "$n" ] && [ "$clok" -ne 1 ]; then rc=1
    elif [ "$pqt" -eq 1 ] && [ "$relsigpq" != "1" ]; then rc=1; relsigerr="its post-quantum signature is missing or does not match"
    elif [ -z "$n" ] && [ "$relsigpq" != "1" ]; then rc=2; relsigerr="its only signature is post-quantum ($tag), which needs OpenSSL 3.5 or later"
    else rc=0; relsigerr=""; [ -n "$n" ] || relsigfp="$relsigpqfp"; fi
    if [ "$rc" -eq 0 ]; then
      relsigsigned="$(tail -n 1 "$d/pqbody" | tr -d '\r' | sed -n 's/^#Signed: \(.*\)$/\1/p; s/^<!-- Signed: \(.*\) -->$/\1/p')"
      hd="$(tail -n 2 "$d/pqbody" | head -n 1 | tr -d '\r' | sed -n 's/^#Signature: \(sigmon\/[0-9][0-9]* .*\)$/\1/p; s/^<!-- Signature: \(sigmon\/[0-9][0-9]* .*\) -->$/\1/p')"
      relsigfile="$(printf '%s\n' "$hd" | sed -n 's/.* file=\([^ ]*\).*/\1/p')"
      relsigproject="$(printf '%s\n' "$hd" | sed -n 's/.* project=\([^ ]*\).*/\1/p')"
      if [ -n "$want" ] && [ "$relsigfile" != "$want" ]; then
        rc=1; relsigerr="it was signed as $relsigfile, not $want"
        [ -n "$relsigfile" ] || relsigerr="its signature does not name the file it was signed for, so it can't be taken as $want"
      fi
    fi
    [ "$rc" -eq 0 ] || { relsigfp=""; relsigpqfp=""; relsigpq=0; relsigpqkind=""; relsigsigned=""; relsigfile=""; relsigproject=""; }
  fi
  rm -rf "$d"
  return "$rc"
}
# ===== Release signature: end =====

# -------------------------------------------------------------------------------------------------------------------------
# fileversion prints the version of the TAILMON script in file $1

fileversion()
{
  sed -n 's/^version="\([^"]*\)".*/\1/p' "$1" 2>/dev/null | head -n 1
}

# -------------------------------------------------------------------------------------------------------------------------
# selfsigsave keeps the installed script as the last verified copy, and writes to JFFS only when it changed

selfsigsave()
{
  if cmp -s "$apppath" "$selfsigbackup" 2>/dev/null; then return 0; fi
  cp -f "$apppath" "${selfsigbackup}.$$" 2>/dev/null && mv -f "${selfsigbackup}.$$" "$selfsigbackup" && return 0
  rm -f "${selfsigbackup}.$$"
  return 1
}

# -------------------------------------------------------------------------------------------------------------------------
# selfsigrestore replaces an altered script with the last verified copy, if that one still passes the check with the keys in file $1

selfsigrestore()
{
  local resttemp="${apppath}.tmp.$$"
  if [ ! -s "$selfsigbackup" ] || cmp -s "$apppath" "$selfsigbackup"; then return 1; fi
  releasesigverify "$selfsigbackup" sh "$1" tailmon.sh || return 1
  cp -f "$selfsigbackup" "$resttemp" 2>/dev/null && chmod 755 "$resttemp" && mv -f "$resttemp" "$apppath" && return 0
  rm -f "$resttemp"
  return 1
}

# -------------------------------------------------------------------------------------------------------------------------
# selfsigalert emails once about each copy that failed the check: $1 = its md5, $2 = the reason, $3 = what was done about it

selfsigalert()
{
  if [ "$amtmemailfailure" != "1" ] || grep -qx "$1" "$selfsigalerted" 2>/dev/null; then return; fi
  { tail -n 19 "$selfsigalerted" 2>/dev/null; echo "$1"; } > "${selfsigalerted}.$$" && mv -f "${selfsigalerted}.$$" "$selfsigalerted"
  sendmessage 1 "TAILMON could not be authenticated" "$2" "$3" >/dev/null 2>&1
}

# -------------------------------------------------------------------------------------------------------------------------
# selfsigcheck checks the installed script's own signature when it changed, or couldn't be authenticated, and replaces an altered one

selfsigcheck()
{
  local newhash result reason restver="" laststate="$selfsigstate" keyfile="/tmp/selfsig.$$" sigline method

  if [ ! -f "$apppath" ]; then
    selfsigstate="missing"; selfsigword="missing"; selfsigcolor="$CYellow"; selfsigreason="$apppath was not found"; selfsighash=""
    return
  fi
  newhash="$(md5sum "$apppath" 2>/dev/null | cut -d' ' -f1)"
  case "$selfsigstate" in
    ok|unsigned) if [ "$newhash" = "$selfsighash" ]; then return; fi ;;
  esac

  # Use the keys of the last verified copy if there is one, as an altered script could bring its own
  sed -n '/^-----BEGIN PUBLIC KEY-----$/,/^-----END PUBLIC KEY-----$/p' "$selfsigbackup" 2>/dev/null > "$keyfile"
  if [ ! -s "$keyfile" ]; then releasepubkeys > "$keyfile"; fi
  releasesigverify "$apppath" sh "$keyfile" tailmon.sh
  result=$?
  reason="$relsigerr"

  # A file that is still being copied fails too, so leave it for the next round
  if [ "$result" -ne 0 ] && [ -n "$selfsighash" ] && [ "$newhash" != "$selfsighash" ]; then
    sleep 3
    if [ "$(md5sum "$apppath" 2>/dev/null | cut -d' ' -f1)" != "$newhash" ]; then rm -f "$keyfile"; return; fi
  fi

  if [ "$result" -eq 1 ] && selfsigrestore "$keyfile"; then
    restver="$(fileversion "$apppath")"
    echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - WARNING: TAILMON failed its release signature check ($reason) and was replaced with the last verified copy (v$restver). Any edits to it were undone." >> $logfile
    echo -e "${CClear}\n${CGreen}[An altered copy of TAILMON was replaced with the last verified copy (v$restver)]${CClear}"
    selfsigalert "$newhash" "$reason" "It was replaced with the last verified copy (v$restver), and any edits to it were undone."
    # Exported, so that the notice is still there after the restart into the verified copy
    export selfsigrestored="$(date +'%b %d %Y %X')"
    export selfsigacked=0
    selfsigrestart=1
    newhash="$(md5sum "$apppath" 2>/dev/null | cut -d' ' -f1)"
    result=0
  fi
  rm -f "$keyfile"

  case $result in
    0) selfsigstate="ok"; selfsigcolor="$CGreen"; selfsigreason=""; selfsigsave ;;
    1) selfsigstate="invalid"; selfsigcolor="${InvRed}${CWhite}"; selfsigreason="Signature does not match - this copy may have been altered" ;;
    2) selfsigstate="unchecked"; selfsigcolor="$CYellow"; selfsigreason="The openssl on this router can't check the signature" ;;
    3) selfsigstate="unsigned"; selfsigcolor="${InvRed}${CWhite}"; selfsigreason="This copy has no release signature" ;;
    *) selfsigstate="no key"; selfsigcolor="$CYellow"; selfsigreason="This copy holds no release key" ;;
  esac
  selfsigword="$selfsigstate"
  if [ "$selfsigstate" = "ok" ] && [ -n "$selfsigrestored" ]; then selfsigword="restored"; selfsigcolor="${InvRed}${CWhite}"; fi
  selfsigsigned="$relsigsigned"
  selfsigkey="$(printf '%.16s' "$relsigfp")"
  selfsigtime="$(date +'%H:%M')"

  # The signature methods, from the signed line that SIGMON writes above the signatures
  sigline="$(grep '^#Signature: sigmon/' "$apppath" 2>/dev/null | tail -n 1)"
  case "$sigline" in
    *" sig=ecdsa-p256-"*) method="ECDSA P-256" ;;
    *" sig=ecdsa-p384-"*) method="ECDSA P-384" ;;
    *" sig=ecdsa-p521-"*) method="ECDSA P-521" ;;
    *" sig=rsa-pss-"*) method="RSA-PSS" ;;
    *) method="" ;;
  esac
  if [ "$relsigpq" = "1" ]; then
    selfsigmethods="${CGreen}$relsigpqkind${method:+ + $method}"
  else
    selfsigmethods="${CGreen}$method"
    case "$sigline" in *" pq="*) selfsigmethods="$selfsigmethods ${CYellow}(post-quantum: needs OpenSSL 3.5)" ;; esac
  fi

  if [ "$newhash" = "$selfsighash" ] && [ "$selfsigstate" = "$laststate" ]; then return; fi
  selfsighash="$newhash"
  if [ -n "$restver" ]; then return; fi
  if [ "$selfsigstate" = "ok" ]; then
    echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON passed its release signature check (key $selfsigkey..., signed ${selfsigsigned:-at an unknown time})." >> $logfile
    return
  fi
  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - WARNING: This copy of TAILMON could not be authenticated: $reason. Official source: $homeurl" >> $logfile
  if [ "$result" -eq 1 ] || [ "$result" -eq 3 ]; then
    selfsigalert "$newhash" "$reason" "It was left in place, as it could not be replaced with a verified copy. Please reinstall TAILMON from the official source."
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# selfsigack hides the warning about a replaced copy; TAILMON keeps showing [restored] until it is restarted

selfsigack()
{
  if [ -z "$selfsigrestored" ] || [ "$selfsigacked" = "1" ]; then return; fi
  export selfsigacked=1
  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Authenticity warning acknowledged. TAILMON shows [restored] until it is restarted." >> $logfile
}

# -------------------------------------------------------------------------------------------------------------------------
# selfsigbanner prints the authenticity warning at the top of the dashboard: a copy that failed the check, or one that was replaced

selfsigbanner()
{
  local line1 line2 line3
  case "$selfsigstate" in
    invalid|unsigned)
      line1="!!! AUTHENTICITY WARNING: This copy of TAILMON could not be authenticated and may have been altered !!!"
      line2="Script: $selfsigstate - reinstall TAILMON from the official source: $homeurl"
      line3="This warning can't be acknowledged. It clears once a correctly signed copy is installed." ;;
    *)
      if [ -z "$selfsigrestored" ] || [ "$selfsigacked" = "1" ]; then return; fi
      line1="!!! AUTHENTICITY WARNING: An altered copy of TAILMON was replaced with the last verified copy !!!"
      line2="Found $selfsigrestored - TAILMON v$version was put back, and any edits to tailmon.sh were undone."
      line3="Press (W) to acknowledge this warning. TAILMON keeps showing [restored] until it is restarted." ;;
  esac
  echo -e "${InvRed}${CWhite} $(printf '%-110s' "$line1")${CClear}"
  echo -e " ${CWhite}$line2${CClear}"
  echo -e "${InvRed}${CWhite} $(printf '%-110s' "$line3")${CClear}"
}

# -------------------------------------------------------------------------------------------------------------------------
# selfsigblock prints the authenticity block at the top of the main setup menu

selfsigblock()
{
  echo -e "${InvGreen} ${CClear} ${CWhite}TAILMON Authenticity:${CClear} script [${selfsigcolor}${selfsigword}${CClear}]"
  if [ "$selfsigstate" = "ok" ]; then
    if [ -n "$selfsigrestored" ]; then echo -e "${InvGreen} ${CClear} ${CRed}Altered copy replaced $selfsigrestored${CClear}"; fi
    echo -e "${InvGreen} ${CClear} ${CWhite}Signed:${CClear} ${CGreen}${selfsigsigned:-unknown}${CClear}"
    echo -e "${InvGreen} ${CClear} ${CWhite}Key:${CClear} ${CGreen}$selfsigkey...${CClear} (checked $selfsigtime)"
    echo -e "${InvGreen} ${CClear} ${CWhite}Methods:${CClear} $selfsigmethods${CClear}"
  else
    echo -e "${InvGreen} ${CClear} ${CWhite}Reason:${CClear} ${CYellow}$selfsigreason${CClear}"
    echo -e "${InvGreen} ${CClear} ${CWhite}Official source:${CClear} $homeurl"
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# blackwhite clears all color variables to display TAILMON in monochrome mode

blackwhite()
{
  CBlack=""
  InvBlack=""
  CRed=""
  InvRed=""
  CGreen=""
  InvGreen=""
  CDkGray=""
  InvDkGray=""
  InvLtGray=""
  CYellow=""
  InvYellow=""
  CBlue=""
  InvBlue=""
  CMagenta=""
  CCyan=""
  InvCyan=""
  CWhite=""
  InvWhite=""
  CClear=""
}

# -------------------------------------------------------------------------------------------------------------------------
# LogoNM is a function that displays the BACKUPMON script name in a cool ASCII font without menu options

logoNM ()
{
  clear
  echo ""
  echo ""
  echo ""
  echo -e "${CDkGray}                      _________    ______    __  _______  _   __"
  echo -e "                     /_  __/   |  /  _/ /   /  |/  / __ \/ | / /"
  echo -e "                      / / / /| |  / // /   / /|_/ / / / /  |/ /"
  echo -e "                     / / / ___ |_/ // /___/ /  / / /_/ / /|  /"
  echo -e "                    /_/ /_/  |_/___/_____/_/  /_/\____/_/ |_/ v$version"
  echo ""
  echo ""
  printf "\r                            ${CGreen}    [ INITIALIZING ]     ${CClear}"
  sleep 1
  clear
  echo ""
  echo ""
  echo ""
  echo -e "${CYellow}                      _________    ______    __  _______  _   __"
  echo -e "                     /_  __/   |  /  _/ /   /  |/  / __ \/ | / /"
  echo -e "                      / / / /| |  / // /   / /|_/ / / / /  |/ /"
  echo -e "                     / / / ___ |_/ // /___/ /  / / /_/ / /|  /"
  echo -e "                    /_/ /_/  |_/___/_____/_/  /_/\____/_/ |_/ v$version"
  echo ""
  echo ""
  printf "\r                            ${CGreen}[ INITIALIZING ... DONE ]${CClear}"
  sleep 1
  printf "\r                            ${CGreen}      [ LOADING... ]     ${CClear}"
  sleep 1
}

logoNMexit ()
{
  clear
  echo ""
  echo ""
  echo ""
  echo -e "${CYellow}                      _________    ______    __  _______  _   __"
  echo -e "                     /_  __/   |  /  _/ /   /  |/  / __ \/ | / /"
  echo -e "                      / / / /| |  / // /   / /|_/ / / / /  |/ /"
  echo -e "                     / / / ___ |_/ // /___/ /  / / /_/ / /|  /"
  echo -e "                    /_/ /_/  |_/___/_____/_/  /_/\____/_/ |_/ v$version"
  echo ""
  echo ""
  printf "\r                            ${CGreen}    [ SHUTTING DOWN ]     ${CClear}"
  sleep 1
  clear
  echo ""
  echo ""
  echo ""
  echo -e "${CDkGray}                      _________    ______    __  _______  _   __"
  echo -e "                     /_  __/   |  /  _/ /   /  |/  / __ \/ | / /"
  echo -e "                      / / / /| |  / // /   / /|_/ / / / /  |/ /"
  echo -e "                     / / / ___ |_/ // /___/ /  / / /_/ / /|  /"
  echo -e "                    /_/ /_/  |_/___/_____/_/  /_/\____/_/ |_/ v$version"
  echo ""
  echo ""
  printf "\r                            ${CGreen}    [ SHUTTING DOWN ]     ${CClear}"
  sleep 1
  printf "\r                            ${CDkGray}      [ GOODBYE... ]     ${CClear}\n\n"
  sleep 1
}

# -------------------------------------------------------------------------------------------------------------------------
# Promptyn is a simple function that accepts y/n input

promptyn()
{   # No defaults, just y or n
  while true; do
    read -p "$1" -n 1 -r yn
      case "${yn}" in
        [Yy]* ) return 0 ;;
        [Nn]* ) return 1 ;;
        * ) echo -e "\nPlease answer y or n.";;
      esac
  done
}

# -------------------------------------------------------------------------------------------------------------------------
# Spinner is a script that provides a small indicator on the screen to show script activity

spinner()
{
  spins=$1

  spin=0
  totalspins=$((spins / 4))
  while [ $spin -le $totalspins ]; do
    for spinchar in / - \\ \|; do
      printf "\r$spinchar"
      sleep 1
    done
    spin=$((spin+1))
  done

  printf "\r"
}

# -------------------------------------------------------------------------------------------------------------------------
# downloadtailmon installs TAILMON from branch $1 (main or develop): 0 installed, 1 download failed, 2 refused (reason in $dlerr)
# It must be signed with a key this copy holds, and not be older, unless it is version $2 (chosen by the user) or from the other track

downloadtailmon()
{
  local dlbranch="$1" dltemp="${apppath}.tmp.$$" dltrack=0 dlver
  if [ "$dlbranch" = "develop" ]; then dltrack=1; fi
  dlerr="Download failed!"

  if ! curl --silent --retry 3 --connect-timeout 3 --max-time 30 --retry-delay 1 --retry-all-errors --fail "https://raw.githubusercontent.com/ViktorJp/TAILMON/${dlbranch}/tailmon.sh" -o "$dltemp" ||
     ! head -n 1 "$dltemp" | grep -q '^#!/bin/sh' ||
     ! sh -n "$dltemp" >/dev/null 2>&1
  then
    rm -f "$dltemp"
    return 1
  fi

  if ! releasesigverify "$dltemp" sh "" tailmon.sh; then
    dlerr="Download refused: $relsigerr."
    rm -f "$dltemp"
    return 2
  fi

  dlver="$(fileversion "$dltemp")"
  if [ "$beta" = "$dltrack" ] && [ "$dlver" != "$2" ] && [ "$(vercompare "$dlver" "$version")" = "lt" ]; then
    dlerr="Download refused: it is v$dlver, older than the installed v$version."
    rm -f "$dltemp"
    return 2
  fi

  if ! chmod 755 "$dltemp" || ! mv -f "$dltemp" "$apppath"; then
    dlerr="The download could not replace $apppath."
    rm -f "$dltemp"
    return 1
  fi

  selfsigsave
  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: The downloaded TAILMON v$dlver passed the release signature check (key $(printf '%.16s' "$relsigfp")..., signed ${relsigsigned:-at an unknown time})." >> $logfile
  return 0
}

# Borrowed from ExtremeFiretop [2026-Apr-11]
ScriptUpdateFromAMTM()
{
    if ! "$doScriptUpdateFromAMTM"
    then
        printf "Automatic script updates via AMTM are currently disabled.\n\n"
        return 1
    fi

    if [ $# -gt 0 ] && [ "$1" = "check" ]
    then return 0
    fi

    # Force a TAILMON download and update
    echo ""
    echo -e "${InvGreen} ${CClear} Downloading latest ${CGreen}TAILMON${CClear}... Please stand by while we add even more Tailscale goodness..."
    downloadtailmon main
    DLsuccess=$?
    if [ "$DLsuccess" -eq 0 ]; then
      echo -e "${InvGreen} ${CClear} TAILMON Download/Update Success."
      echo ""
    elif [ "$DLsuccess" -eq 2 ]; then
      echo -e "${InvRed} ${CClear} $dlerr TAILMON v$version has not been changed."
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: TAILMON update from AMTM was not installed. $dlerr Current version was left unchanged." >> $logfile
      echo ""
    else
      echo -e "${InvRed} ${CClear} TAILMON Download/Update Failed. Please check all the things."
      echo ""
    fi

    return "$DLsuccess"
}

# -------------------------------------------------------------------------------------------------------------------------
# Preparebar and Progressbar is a script that provides a nice progressbar to show script activity

preparebar()
{
  barlen=$1
  barspaces=$(printf "%*s" "$1")
  barchars=$(printf "%*s" "$1" | tr ' ' "$2")
}

# Read exactly one visible menu command followed by Enter; pasted multi-character input is ignored
readmenucommand()
{
  key_press=""
  menu_line_submitted=0
  ttydev="$(tty 2>/dev/null)"

  if [ -z "$ttydev" ] || [ "$ttydev" = "not a tty" ]; then
     return 1
  fi

  if IFS= read -r -t 1 key_press < "$ttydev"
  then
     menu_line_submitted=1
     [ "${#key_press}" -eq 1 ]
     return $?
  fi

  key_press=""
  return 1
}

# Redraws the fixed-width status without touching the input area after it - modified by Martinski W. [2026-Sep-16]
drawprogressprompt()
{
  local status_text="$1"
  local input_text="$2"

  laststatustext="$status_text"
  lastinputtext="$input_text"

  if [ "$progresspromptactive" -ne 1 ]
  then
     printf "\e[2K\e[G%b %s\e[2D" "$status_text" "$input_text"
     progresspromptactive=1
  else
     # Save current cursor position, redraw status field, then restore cursor. #
     printf "\e7\e[G%b\e8" "$status_text"
  fi
}

# Restores a clean prompt after a line that was not exactly one character - modified by Martinski W. [2026-Sep-16]
resetinvalidprogressinput()
{
  printf "\e[1A\e[2K\e[G%b %s\e[2D" "$laststatustext" "$lastinputtext"
}

# Discard input left over from an interactive command, so that it is not read as a menu selection
drainpendingttyinput()
{
  local ttydev discarded_input

  ttydev="$(tty 2>/dev/null)"
  if [ -z "$ttydev" ] || [ "$ttydev" = "not a tty" ]; then
    return 0
  fi

  # One character at a time also clears a partial line; the one-second timeout confirms the queue is empty
  while IFS= read -r -n 1 -t 1 discarded_input < "$ttydev"; do
    :
  done
}

# Monitoring Mode requires the complete Tailscale installation; every launch path uses this check
tailscaleready()
{
  [ -x "/opt/bin/tailscale" ] &&
  [ -x "/opt/bin/tailscaled" ] &&
  [ -f "/opt/etc/init.d/S06tailscaled" ]
}

monitoringblocked()
{
  echo ""
  echo -e "${CRed}TAILMON Monitoring Mode is unavailable because Tailscale is not fully installed.${CClear}"
  echo -e "Install Tailscale using option 1 before launching Monitoring Mode."
  echo ""

  if [ "$1" = "pause" ]; then
    read -rsp $'Press any key to continue...\n' -n1 key
  fi
}

progressbaroverride()
{
  insertspc=" "
  bypasswancheck=0

  [ "$1" -eq 1 ] && progresspromptactive=0

  if [ $1 -eq -1 ]; then
    printf "\r  $barspaces\r"
  else
    if [ ! -z $7 ] && [ $1 -ge $7 ]; then
      barch=$(($7*barlen/$2))
      barsp=$((barlen-barch))
      progr=$((100*$1/$2))
    else
      barch=$(($1*barlen/$2))
      barsp=$((barlen-barch))
      progr=$((100*$1/$2))
    fi

    if [ ! -z $6 ]; then AltNum=$6; else AltNum=$1; fi

    if [ "$5" == "Standard" ]; then
      # Zero-pad the timer and percent, so the status keeps its length and never disturbs the input area after it
      tlwidth=${#2}
      AltNumPadded=$(printf "%0${tlwidth}d" "$AltNum")
      progrPadded=$(printf "%03d" "$progr")
      drawprogressprompt "${InvGreen} ${CClear} ${CWhite}${InvDkGray}${AltNumPadded}${4} / ${progrPadded}%${CClear} [${CGreen}e${CClear}=Exit]${CClear}" "[Key+Enter?  ]"
    fi
  fi

  # Require one command character followed by Enter. Pasted text is ignored.
  if readmenucommand; then
      progresspromptactive=0
      echo ""
      case $key_press in
          [Aa]) vconfig;;
          [Cc]) vsetup;;
          [Dd]) tsdown;;
          [Ee]) logoNMexit; echo -e "${CClear}\n"; exit 0;;
          [Kk]) vconfig;;
          [Ll]) vlogs;;
          [Mm]) timerloopconfig;;
          [Oo]) if [ "$tsoperatingmode" == "Custom" ]; then customconfig; fi;;
          [Rr]) restarttsc;;
          [Ss]) startts;;
          [Tt]) stopts;;
          [Uu]) tsup;;
          [Ww]) selfsigack; timer=$timerloop;;
          *) timer=$timerloop;;
      esac
  elif [ "$menu_line_submitted" -eq 1 ]; then
      resetinvalidprogressinput
  fi
}

progressbarpause()
{
  insertspc=" "
  bypasswancheck=0

  [ "$1" -eq 1 ] && progresspromptactive=0

  if [ "$1" -eq -1 ]
  then
     printf "\r  $barspaces\r"
  else
    if [ $# -gt 6 ] && [ -n "$7" ] && [ "$1" -ge "$7" ]
    then
       barch="$(($7*barlen/$2))"
       barsp="$((barlen-barch))"
       progr="$((100*$1/$2))"
    else
       barch="$(($1*barlen/$2))"
       barsp="$((barlen-barch))"
       progr="$((100*$1/$2))"
    fi

    if [ $# -gt 5 ] && [ -n "$6" ]; then AltNum="$6" ; else AltNum="$1" ; fi

    if [ "$5" = "Standard" ]
    then
       drawprogressprompt "${InvGreen} ${CClear} ${CWhite}${InvDkGray}Continuing in $AltNum/5...${CClear} [${CGreen}s${CClear}=Setup] [${CGreen}e${CClear}=Exit]${CClear}" "[Key+Enter?  ]"
    fi
  fi

  # Require one command character followed by Enter. Pasted text is ignored.
  if readmenucommand
  then
      progresspromptactive=0
      echo ""
      case $key_press in
          [Ss]) vsetup;;
          [Ee]) logoNMexit; echo -e "${CClear}\n"; exit 0;;
      esac
  elif [ "$menu_line_submitted" -eq 1 ]; then
      resetinvalidprogressinput
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# Initial setup menu

initialsetup()
{
    clear
    echo -e "${InvGreen} ${InvDkGray}${CWhite} TAILMON Initial Setup                                                                 ${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} TAILMON has not been configured yet, and Tailscale will need to be installed and${CClear}"
    echo -e "${InvGreen} ${CClear} configured. You can choose between 'Express Install' and 'Advanced Install'.${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} 1) Express Install will automatically download and install Tailscale, choosing the${CClear}"
    echo -e "${InvGreen} ${CClear} 'Userspace' mode of operation and configures it to advertise routes of your local${CClear}"
    echo -e "${InvGreen} ${CClear} subnet by default. A URL prompt will appear which will require you to copy this link"
    echo -e "${InvGreen} ${CClear} into your browser to connect this device to your tailnet."
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} 2) Advanced Install will launch the TAILMON Setup/Configuration Menu, and allows${CClear}"
    echo -e "${InvGreen} ${CClear} you to manually choose your preferred settings, such as 'Kernel' vs. 'Userspace'${CClear}"
    echo -e "${InvGreen} ${CClear} mode, and letting you pick the exit node option along with additional subnets."
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} Before starting, please familiarize yourself with how Tailscale works. Please use${CClear}"
    echo -e "${InvGreen} ${CClear} @ColinTaylor's Wiki available here:${CClear}"
    echo -e "${InvGreen} ${CClear} https://github.com/Asuswrt-Merlin/asuswrt-merlin.ng/wiki/Installing-Tailscale-through-Entware${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} It is also advised to have an account set and ready to go on https://tailscale.com${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
    echo ""
    read -p "Please select? (1=Express Install, 2=Advanced Install, e=Exit): " SelectSetup
      case $SelectSetup in
        1)
        echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON Express Install initiated." >> $logfile
        expressinstall;;

        2)
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON Advanced Install initiated." >> "$logfile"
          saveconfig
          exec sh /jffs/scripts/tailmon.sh -setup
          ;;

        [Ee]) echo -e "${CClear}"; echo ""; exit 0;;
      esac
}

# -------------------------------------------------------------------------------------------------------------------------
# Expressinstall script

expressinstallfail()
{
  express_error="$1"

  echo ""
  echo -e "${CRed}ERROR: $express_error${CClear}"
  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Express Install failed: $express_error" >> "$logfile"
  echo ""
  read -rsp $'Press any key to return to setup...\n' -n1 key

  exec sh /jffs/scripts/tailmon.sh -setup
  exit 1
}

expressinstall()
{
  echo ""
  echo -e "Ready to Express Install Tailscale?"
  if promptyn "[y/n]: "
  then
    if [ ! -d "/opt" ]; then
      clear
      echo -e "${CRed}ERROR: Entware was not found on this router...${CClear}"
      echo -e "Please install Entware using the AMTM utility before proceeding..."
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Entware was not found installed on router. Please investigate." >> "$logfile"
      echo ""
      read -rsp $'Press any key to continue...\n' -n1 key
      exit 1
    fi
  else
    echo ""
    echo -e "${CClear}"
    exit 0
  fi

  echo ""
  echo -e "\n${CGreen}Updating Entware Packages...${CClear}"
  echo ""
  if ! opkg update; then
    expressinstallfail "Unable to update the Entware package lists."
  fi

  echo ""
  echo -e "Installing Entware ${CGreen}CoreUtils-Timeout${CClear} Package...${CClear}"
  echo ""
  if ! opkg install coreutils-timeout; then
    expressinstallfail "Unable to install the Entware coreutils-timeout package."
  fi

  echo ""
  echo -e "Installing Entware ${CGreen}Screen${CClear} Package...${CClear}"
  echo ""
  if ! opkg install screen; then
    expressinstallfail "Unable to install the Entware screen package."
  fi

  echo ""
  echo -e "${CGreen}Installing Tailscale Package(s)...${CClear}"
  echo ""
  archker=$(opkg print-architecture | grep "armv7-2.6")
  if [ -z "$archker" ]; then
    tspackage="tailscale"
  else
    tspackage="tailscale_nohf"
  fi

  if ! opkg install "$tspackage"; then
    expressinstallfail "Unable to install the Entware $tspackage package."
  fi

  if [ ! -x "/opt/bin/tailscale" ] ||
     [ ! -x "/opt/bin/tailscaled" ] ||
     [ ! -f "/opt/etc/init.d/S06tailscaled" ]; then
    expressinstallfail "The Tailscale binaries or service script were not installed correctly."
  fi

  echo ""
  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Entware package installed." >> "$logfile"

  echo -e "${CGreen}Updating Tailscale Binary to latest version..."
  echo ""
  echo -e "Executing: tailscale update --yes${CClear}"
  echo ""

  tsversion_before="$(tailscale version 2>/dev/null | awk 'NR==1 {print $1}')"
  tailscale update --yes
  tsupdate_rc=$?
  tsversion_after="$(tailscale version 2>/dev/null | awk 'NR==1 {print $1}')"

  if [ -z "$tsversion_after" ]; then
    expressinstallfail "The installed Tailscale version could not be verified after the update."
  fi

  if [ "$tsupdate_rc" -ne 0 ]; then
    if [ "$tsversion_after" = "$tsversion_before" ]; then
      expressinstallfail "The Tailscale binary update failed."
    fi

    # Tailscale can return an error after updating both binaries, as it can't restart an Entware service
    echo ""
    echo -e "${CYellow}WARNING: tailscale update returned an error, but the binary changed from"
    echo -e "v$tsversion_before to v$tsversion_after and was verified successfully.${CClear}"
  fi

  if [ ! -x "/opt/bin/tailscale" ] || [ ! -x "/opt/bin/tailscaled" ]; then
    expressinstallfail "The updated Tailscale binaries are not executable."
  fi

  echo ""
  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale binary verified at version $tsversion_after." >> "$logfile"

  echo -e "${CGreen}Applying settings for Userspace mode of operation...${CClear}"

  tsoperatingmode="Userspace"
  precmd=""
  args="--tun=userspace-networking --state=/opt/var/tailscaled.state --statedir=/opt/var/lib/tailscale"
  preargs="nohup"
  saveconfig

  echo ""
  echo -e "${CGreen}Applying settings to Tailscale service and connection...${CClear}"

  if ! sed -i "s/^ARGS=.*/ARGS=\"--tun=userspace-networking\ --state=\/opt\/var\/tailscaled.state\ --statedir=\/opt\/var\/lib\/tailscale\"/" "/opt/etc/init.d/S06tailscaled"; then
    expressinstallfail "Unable to apply the Userspace ARGS setting to S06tailscaled."
  fi

  if ! sed -i "s/^PREARGS=.*/PREARGS=\"nohup\"/" "/opt/etc/init.d/S06tailscaled"; then
    expressinstallfail "Unable to apply the Userspace PREARGS setting to S06tailscaled."
  fi

  if ! sed -i -e '/^PRECMD=/d' "/opt/etc/init.d/S06tailscaled"; then
    expressinstallfail "Unable to remove the PRECMD setting from S06tailscaled."
  fi

  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Userspace Mode settings have been applied." >> "$logfile"

  # Remove the legacy firewall-start entry if found.
  if [ -f "/jffs/scripts/firewall-start" ] &&
     grep -q -F "if [ -x /opt/bin/tailscale ]; then tailscale down; tailscale up; fi" "/jffs/scripts/firewall-start"; then
    sed -i -e '/tailscale down/d' "/jffs/scripts/firewall-start"
  fi

  echo ""
  echo -e "${CGreen}Starting Tailscale service...${CClear}"
  echo ""
  if ! /opt/etc/init.d/S06tailscaled start; then
    expressinstallfail "The Tailscale service command failed to start."
  fi

  service_ready=0
  service_wait=0
  while [ "$service_wait" -lt 5 ]
  do
    sleep 1
    if /opt/etc/init.d/S06tailscaled check >/dev/null 2>&1; then
      service_ready=1
      break
    fi
    service_wait=$((service_wait+1))
  done

  if [ "$service_ready" -ne 1 ]; then
    expressinstallfail "tailscaled did not remain running after startup."
  fi

  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Service started and verified." >> "$logfile"

  echo ""
  echo ""
  echo -e "${CGreen}Starting Tailscale connection...${CClear}"
  echo ""
  echo -e "${CGreen}Please copy the authentication link below into your browser and connect this device"
  echo -e "to your tailnet. Do not paste the link back into the TAILMON terminal.${CClear}"
  echo ""

  advroutescmd="--advertise-routes=$routes"
  if [ "$sshenable" -eq 1 ]; then
    sshcmd=" --ssh"
  else
    sshcmd=""
  fi

  echo -e "${CGreen}Executing: tailscale up $advroutescmd$sshcmd${CClear}"
  echo ""
  if ! tailscale up $advroutescmd$sshcmd; then
    expressinstallfail "The Tailscale connection did not start correctly."
  fi

  if ! tailscale status >/dev/null 2>&1; then
    expressinstallfail "The Tailscale connection could not be verified after authentication."
  fi

  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Connection started and verified." >> "$logfile"

  echo ""
  echo ""
  echo -e "${CGreen}Express Install Completed Successfully!${CClear}"
  echo ""
  read -rsp $'Press any key to continue...\n' -n1 key

  exec sh /jffs/scripts/tailmon.sh -noswitch
  echo -e "${CClear}"
  exit 0
}

# -------------------------------------------------------------------------------------------------------------------------
# Install script

installts()
{
  clear
  echo -e "${InvGreen} ${InvDkGray}${CWhite} Install Tailscale                                                                     ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} This installer will download and install Tailscale from the Entware respository."
  echo -e "${InvGreen} ${CClear} It will also check for any prerequisites before install commences. You will also"
  echo -e "${InvGreen} ${CClear} have the opportunity to download the latest version directly from Tailscale"
  echo -e "${InvGreen} ${CClear} once the Entware version has been installed during ths process."
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo ""
  echo -e "Install Tailscale?"
  if promptyn "[y/n]: "
    then
      if [ -d "/opt" ]; then # Does entware exist? If yes proceed, if no error out.
        echo ""
        echo -e "\n${CGreen}Updating Entware Packages...${CClear}"
        echo ""
        opkg update
        echo ""
        echo -e "${CGreen}Installing Tailscale Package(s)...${CClear}"
        echo ""
        archker=$(opkg print-architecture | grep "armv7-2.6")
        if [ -z "$archker" ]; then
          opkg install tailscale
        else
          opkg install tailscale_nohf #install special tailscale package for arm7 kernel 2.6
        fi
        echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Entware package installed." >> $logfile

        # The Entware package creates a fresh S06tailscaled, so apply the operating mode already selected in TAILMON
        if [ ! -f "/opt/etc/init.d/S06tailscaled" ]; then
          echo ""
          echo -e "${CRed}ERROR: Tailscale service script was not found after installation.${CClear}"
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: S06tailscaled was not found after package installation." >> "$logfile"
          echo ""
          read -rsp $'Press any key to continue...\n' -n1 key
          return 1
        fi

        echo ""
        echo -e "${CGreen}Applying selected $tsoperatingmode operating mode...${CClear}"
        case "$tsoperatingmode" in
          Userspace)
            applyuserspacemode
            ;;
          Kernel)
            applykernelmode
            ;;
          Custom)
            # applycustommode resets the custom settings, so restore the user's commandline and apply the saved values
            savedcmdline="$customcmdline"
            applycustommode
            customcmdline="$savedcmdline"
            applycustomchanges
            ;;
          *)
            echo -e "${CRed}ERROR: Unknown operating mode: $tsoperatingmode${CClear}"
            echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Unknown operating mode '$tsoperatingmode' after package installation." >> "$logfile"
            echo ""
            read -rsp $'Press any key to continue...\n' -n1 key
            return 1
            ;;
        esac

        echo ""
        read -rsp $'Press any key to continue...\n' -n1 key
      else
        clear
        echo -e "${CRed}ERROR: Entware was not found on this router...${CClear}"
        echo -e "Please install Entware using the AMTM utility before proceeding..."
        echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Entware was not found on router. Please investigate." >> $logfile
        echo ""
        read -rsp $'Press any key to continue...\n' -n1 key
        exit 1
      fi
    else
      echo ""
      echo -e "${CClear}[Installation cancelled]"
      sleep 1
      return
  fi
  resettimer=1

  echo ""
  echo -e "${CClear}Update Tailscale to the latest version?"
  if promptyn "[y/n]: "
    then
      echo ""
      echo -e "${CGreen}Updating Tailscale Binary${CClear}"
      echo ""
      echo -e "${CGreen}Executing: tailscale update${CClear}"
      echo ""
      tailscale update
      echo -e "${CClear}"
      echo ""
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale binary updated to latest available version." >> $logfile
      echo ""
      read -rsp $'Press any key to continue...\n' -n1 key
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# Uninstall script

uninstallts()
{
  clear
  echo -e "${InvGreen} ${InvDkGray}${CWhite} Uninstall Tailscale                                                                   ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} This uninstaller utility will remove Tailscale Entware packages from your router"
  echo -e "${InvGreen} ${CClear} along with all files and modifications made to Tailscale."
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo ""
  echo -e "Uninstall Tailscale?"
  if promptyn "[y/n]: "
    then
      if [ -f /opt/bin/tailscale ]; then
        if [ -d "/opt" ]; then # Does entware exist? If yes proceed, if no error out.
          echo ""
          echo -e "\n${CGreen}Shutting down Tailscale...${CClear}"

          tailscale logout
          tailscale down

          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Connection shut down and logged out." >> $logfile

          /opt/etc/init.d/S06tailscaled stop

          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Service shut down." >> $logfile
          echo ""
          echo -e "\n${CGreen}Removing firewall-start entries...${CClear}"

          #remove firewall-start entry if found
          if [ -f /jffs/scripts/firewall-start ]; then
            if grep -q -F "if [ -x /opt/bin/tailscale ]; then tailscale down; tailscale up; fi" /jffs/scripts/firewall-start; then
              sed -i -e '/tailscale down/d' /jffs/scripts/firewall-start
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: firewall-start entries removed." >> $logfile
            fi
          fi

          echo ""
          echo -e "\n${CGreen}Updating Entware Packages...${CClear}"
          echo ""

          opkg update

          echo ""
          echo -e "${CGreen}Uninstalling Entware Tailscale Package(s)...${CClear}"
          echo ""

          archker=$(opkg print-architecture | grep "armv7-2.6")
          if [ -z "$archker" ]; then
            opkg remove tailscale
          else
            opkg remove tailscale_nohf #remove special tailscale package for arm7 kernel 2.6
          fi

          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Entware package removed." >> $logfile

          # Removed the various folders tailscale could hide
          rm -f /opt/var/tailscaled.state >/dev/null 2>&1
          rm -r /opt/var/lib/tailscale >/dev/null 2>&1
          rm -r /opt/var/run/tailscale >/dev/null 2>&1
          rm -r /var/run/tailscale >/dev/null 2>&1
          rm -r /var/lib/tailscale >/dev/null 2>&1

          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale files and folders removed." >> $logfile
          echo ""
          read -rsp $'Press any key to continue...\n' -n1 key
        else
          clear
          echo -e "${CRed}ERROR: Entware was not found on this router...${CClear}"
          echo -e "Please install Entware using the AMTM utility before proceeding..."
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Entware not found on router. Please investigate." >> $logfile
          echo ""
          read -rsp $'Press any key to continue...\n' -n1 key
          exit 1
        fi
      else
        echo ""
        echo -e "\n${CGreen}Tailscale was not found installed on this router.${CClear}"
        echo ""
        read -rsp $'Press any key to continue...\n' -n1 key
      fi
  fi
  resettimer=1
}

# -------------------------------------------------------------------------------------------------------------------------
# start service script

startts()
{
      printf "\33[2K\r"
      printf "${CGreen}\r[Starting Tailscale Service]"
      sleep 1
      printf "\33[2K\r"
      echo -e "${CGreen}Messages:"
      echo ""
      /opt/etc/init.d/S06tailscaled start
      tsstat=$?
      if [ "$tsstat" -ne 0 ];
        then
          echo ""
          echo -e "${CRed}ERROR: Tailscale Service did not start correctly${CClear}"
          echo ""
          #Display a standard timer#
          timer=0
          while [ $timer -le 5 ]
          do
            timer="$((timer+1))"
            preparebar 46 "|"
            progressbarpause $timer 5 "" "s" "Standard"
          done
          printf "\33[2K\r"
      fi

      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Service started." >> $logfile
      echo ""
      resettimer=1
}

# -------------------------------------------------------------------------------------------------------------------------
# stop service script

stopts()
{
      printf "\33[2K\r"
      printf "${CGreen}\r[Stopping Tailscale Service]"
      sleep 1
      printf "\33[2K\r"
      echo -e "${CGreen}Messages:"
      echo ""
      /opt/etc/init.d/S06tailscaled stop
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Service stopped." >> $logfile
      echo ""
      resettimer=1
}

# -------------------------------------------------------------------------------------------------------------------------
# restart service and connection

restarttsc()
{
      printf "\33[2K\r"
      printf "${CGreen}\r[Restarting Tailscale Service/Connection]${CClear}"
      sleep 1

      tsdown
      stopts

      #make mods to the S06tailscaled service for Userspace mode
      if [ "$tsoperatingmode" == "Userspace" ]; then
        applyuserspacemode
      #make mods to the S06tailscaled service for Kernel mode
      elif [ "$tsoperatingmode" == "Kernel" ]; then
        applykernelmode
      #make mods to the S06tailscaled service for Custom mode
      elif [ "$tsoperatingmode" == "Custom" ]; then
        applycustomchanges
      fi

      startts
      tsup

      echo ""
      printf "\33[2K\r"
      printf "${CGreen}\r[Tailscale Service/Connection Successfully Restarted]${CClear}"
      echo -e "\n"
      read -rsp $'Press any key to continue...\n' -n1 key
}

# -------------------------------------------------------------------------------------------------------------------------
# Tailscale reset connection routine

tsreset()
{
      printf "\33[2K\r"
      printf "${CGreen}\r[Initiating Forced Tailscale Connection Reset]"
      sleep 1
      echo -e "\n"
      echo -e "${CRed}WARNING:${CClear} Executing this function will send a 'tailscale up --reset' command which "
      echo -e "will reset any default switches that are configured on your Tailscale connection. "
      echo -e "This action may be necessary at times when these switches are inadvertently set and "
      echo -e "registered with Tailscale, or due to switch functionality being altered or changed "
      echo -e "by the Tailscale developers themselves. Once the '--reset' switch has been sent, "
      echo -e "TAILMON will reinitialize the connection back to its regular defaults."
      echo ""
      echo -e "${CRed}PLEASE NOTE:${CClear} If you have configured any custom commandline switches that you want "
      echo -e "to reset, you would need to run your own custom Tailscale command in a separate "
      echo -e "prompt to disable the switch that is currently enabled. Please know that the switch "
      echo -e "itself is not removed, but basically disabled. Please consider finding more info at "
      echo -e "the https://tailscale.com/kb site for other references. Examples: "
      echo -e "${CGreen}tailscale up --accept-routes=false${CClear} -or-"
      echo -e "${CGreen}tailscale up --advertise-routes=${CClear}"
      echo ""
      echo -e "Reset Tailscale Connection?"
      if promptyn "[y/n]: "
        then
          echo -e "\n"

          tsdown

          echo "Executing: tailscale up --reset"
          echo ""
          tailscale up --reset
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Connection Reset using --reset switch." >> $logfile

          echo ""
          tsdown
          tsup

          echo ""
          printf "\33[2K\r"
          printf "${CGreen}\r[Tailscale Connection Successfully Reset]${CClear}"
          echo -e "\n"
          read -rsp $'Press any key to continue...\n' -n1 key
      fi
}

# -------------------------------------------------------------------------------------------------------------------------
# tsstatusflag sets $statusflag to --verbose if the installed Tailscale ($1 = its version) knows that switch, and asks once per version

tsstatusflag()
{
  if [ "$1" = "$statusflagver" ]; then return; fi
  statusflagver="$1"
  statusflag=""
  if tailscale status --help 2>&1 | grep -q '^ *--verbose'; then statusflag="--verbose"; fi
}

# -------------------------------------------------------------------------------------------------------------------------
# Tailscale connection up

tsup()
{
      printf "\33[2K\r"
      printf "${CGreen}\r[Activating Tailscale Connection]"
      sleep 1
      printf "\33[2K\r"

      if [ $exitnode -eq 1 ]; then exitnodecmd="--advertise-exit-node "; else exitnodecmd=""; fi
      if [ $advroutes -eq 1 ]; then advroutescmd="--advertise-routes=$routes "; else advroutescmd=""; fi
      if [ $accroutes -eq 1 ]; then accroutescmd="--accept-routes "; else accroutescmd=""; fi
      if [ $sshenable -eq 1 ]; then sshcmd="--ssh"; else sshcmd=""; fi

      echo -e "${CGreen}Messages:${CClear}"
      echo ""

      if [ "$tsoperatingmode" == "Custom" ]; then
        tsupcmd="$customcmdline"
      else
        tsupcmd="$exitnodecmd$advroutescmd$accroutescmd$sshcmd"
      fi

      # Tailscale refuses a command that leaves out a setting still in use, so reset the old ones in the same command
      if [ "$tsresetup" == "1" ]; then tsupcmd="--reset $tsupcmd"; fi

      echo "Executing: tailscale up $tsupcmd"
      echo ""
      tailscale up $tsupcmd
      tsstat=$?
      if [ "$tsstat" -ne 0 ];
        then
          echo -e "${CRed}ERROR: Tailscale Connection did not start correctly${CClear}"
          echo ""
          #Display a standard timer#
          timer=0
          while [ $timer -le 5 ]
          do
            timer="$((timer+1))"
            preparebar 46 "|"
            progressbarpause $timer 5 "" "s" "Standard"
          done
          printf "\33[2K\r"
      elif [ "$tsresetup" == "1" ]; then
          tsresetup=0
          saveconfig
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Connection Reset using --reset switch." >> $logfile
      fi

      # `tailscale up` may leave pasted authentication text queued, so drain it before returning to the menu
      drainpendingttyinput

      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Connection started." >> $logfile
      resettimer=1
}

# -------------------------------------------------------------------------------------------------------------------------
# Tailscale connection down

tsdown()
{
      printf "\33[2K\r"
      printf "${CGreen}\r[Bringing Tailscale Connection Down]"
      sleep 1
      printf "\33[2K\r"
      echo -e "${CGreen}Messages:${CClear}"
      echo ""
      echo "Executing: tailscale down"
      echo ""
      tailscale down
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale Connection stopped." >> $logfile
      resettimer=1
}

# -------------------------------------------------------------------------------------------------------------------------
# Force Tailscale Binary update

tsupdate()
{
      printf "\33[2K\r"
      printf "${CGreen}\r[Updating Tailscale Binary]"
      sleep 1
      printf "\33[2K\r"

      echo -e "${CGreen}Messages:${CClear}"
      echo ""

      echo "Executing: tailscale update"
      echo ""
      tailscale update

      echo ""
      echo -e "Restart Tailscale?"
      if promptyn "[y/n]: "
        then
        echo ""; echo ""
        restarttsc
      fi

      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale binary updated to latest available version." >> $logfile
      resettimer=1
}

# -------------------------------------------------------------------------------------------------------------------------
# Force Tailscale Binary update to latest BETA

tsbeta()
{
  printf "\33[2K\r"
  printf "${CGreen}\r[Updating Tailscale Binary to Latest BETA]"
  sleep 1
  printf "\33[2K\r"

  echo -e "${CGreen}Messages:${CClear}"
  echo ""

  echo "Executing: tailscale update --track unstable"
  echo ""
  tailscale update --track unstable

  echo ""
  echo -e "Restart Tailscale?"
  if promptyn "[y/n]: "
    then
    echo ""; echo ""
    restarttsc
  fi

  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale binary updated to latest BETA version." >> $logfile
  resettimer=1
}

# -------------------------------------------------------------------------------------------------------------------------
# setipforwarding is a function that enables or disables IP forwarding on the router
setipforwarding()
{
  # Check if IPv4 forwarding is already enabled. if so, we assume this is either already set, or managed elsewhere
  if [ -f "/proc/sys/net/ipv4/ip_forward" ] && grep -q "^1$" /proc/sys/net/ipv4/ip_forward; then
    return
  fi

  echo 1 > /proc/sys/net/ipv4/ip_forward
  echo 1 > /proc/sys/net/ipv6/conf/all/forwarding
  if [ ! -f "/jffs/scripts/init-start" ]; then
    echo "#!/bin/sh" > /jffs/scripts/init-start
    chmod 755 /jffs/scripts/init-start
  fi
  if ! grep -q -F "echo 1 > /proc/sys/net/ipv4/ip_forward" /jffs/scripts/init-start; then
    echo "echo 1 > /proc/sys/net/ipv4/ip_forward" >> /jffs/scripts/init-start
  fi
  if ! grep -q -F "echo 1 > /proc/sys/net/ipv6/conf/all/forwarding" /jffs/scripts/init-start; then
    echo "echo 1 > /proc/sys/net/ipv6/conf/all/forwarding" >> /jffs/scripts/init-start
  fi
  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: IP Forwarding enabled." >> $logfile
}

# -------------------------------------------------------------------------------------------------------------------------
# booleantoyesno converts boolean values to yes or no for display
booleantoyesno()
{
  if [ "$1" -eq 1 ]; then
    echo "Yes"
  else
    echo "No"
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# vercompare compares version $1 with $2, ignoring any beta suffix, and echoes "gt", "lt", or "eq"
vercompare()
{
  awk -v v1="$1" -v v2="$2" 'BEGIN {
    n1=split(v1,a,".")
    n2=split(v2,b,".")
    n=(n1>n2)?n1:n2
    for(i=1;i<=n;i++) {
      x=(i<=n1)?a[i]+0:0
      y=(i<=n2)?b[i]+0:0
      if (x>y) { print "gt"; exit }
      if (x<y) { print "lt"; exit }
    }
    print "eq"
  }'
}

# -------------------------------------------------------------------------------------------------------------------------
# autoupdate will automatically download and install new TAILMON scripts and Tailscale binaries - run via CRON job/switch

autoupdate()
{

  clear

  # Put TAILMON into maintenance mode
  echo > /jffs/addons/tailmon.d/updating.txt
  auresult="successfully"

  #Display tailmon client header
  echo -en "${InvGreen} ${InvDkGray} TAILMON - v"
  printf "%-8s" $version
  echo -e "                      ${CWhite}Run Auto Update${InvDkGray}                  $tzspaces$(date) ${CClear}"
  echo ""

  if [ "$updatetm" -eq 1 ]
    then
      printf "\33[2K\r"
      printf "${CGreen}\r[Checking Local TAILMON Version]"

      # Copy current version of script into a version file
      echo "$version" > "/jffs/addons/tailmon.d/localver.txt"
      sleep 1

      printf "\33[2K\r"

      # Download the latest version file from the source repository
      if [ "$track" = "1" ]
        then
        printf "${CGreen}\r[Checking TAILMON BETA Version]"
        curl --silent --retry 3 --connect-timeout 3 --max-time 6 --retry-delay 1 --retry-all-errors --fail "https://raw.githubusercontent.com/ViktorJp/TAILMON/develop/version.txt" -o "/jffs/addons/tailmon.d/beta.txt"
      else
        printf "${CGreen}\r[Checking Official TAILMON Version]"
        curl --silent --retry 3 --connect-timeout 3 --max-time 6 --retry-delay 1 --retry-all-errors --fail "https://raw.githubusercontent.com/ViktorJp/TAILMON/main/version.txt" -o "/jffs/addons/tailmon.d/version.txt"
      fi

      officialverchk=$? # Must directly follow the download block to capture its exit status
      sleep 1
      if [ $officialverchk -ne 0 ]
        then
        printf "\33[2K\r"
        printf "${CGreen}\r[Unable to Determine TAILMON Version...Exiting]\n"
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Unable to determine TAILMON version -- please check your internet connection. Autoupdate exiting." >> $logfile
        echo -e "${CClear}"
        sendmessage 1 "Unable to reach TAILMON repository"
        sleep 1
        rm -f /jffs/addons/tailmon.d/updating.txt >/dev/null 2>&1
        exit 1
      fi
      sleep 1

      printf "\33[2K\r"
      printf "${CGreen}\r[Comparing TAILMON Versions]"
      sleep 1

      # Check differences in version and download if newer official version is present
      if [ "$track" = "1" ]; then
        localver=$(cat "/jffs/addons/tailmon.d/localver.txt")
        serverver=$(cat "/jffs/addons/tailmon.d/beta.txt")
      else
        localver=$(cat "/jffs/addons/tailmon.d/localver.txt")
        serverver=$(cat "/jffs/addons/tailmon.d/version.txt")
      fi
      if [ "$localver" != "$serverver" ]
        then
          printf "\33[2K\r"

          if [ "$track" = "1" ]
            then
            printf "${CGreen}\r[Downloading New TAILMON BETA v$serverver]\n"
            downloadtailmon develop
          else
            printf "${CGreen}\r[Downloading New TAILMON STABLE v$serverver]\n"
            downloadtailmon main
          fi

          officialver=$? # Must directly follow the download block to capture its exit status
          echo -e "${CClear}"
          sleep 1
          if [ $officialver -eq 1 ]
            then
              printf "\33[2K\r"
              printf "${CGreen}\r[Unable to Download TAILMON...Exiting]\n"
            echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Unable to download TAILMON -- please check your internet connection. Autoupdate exiting." >> $logfile
              echo -e "${CClear}"
              sendmessage 1 "Unable to reach TAILMON repository"
              sleep 1
              rm -f /jffs/addons/tailmon.d/updating.txt >/dev/null 2>&1
              exit 1
          fi
          if [ $officialver -eq 2 ]
            then
              auresult="without updating TAILMON"
              printf "${CGreen}\r[TAILMON Update Refused]\n"
              echo -e "${CClear}$dlerr"
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: TAILMON update was not installed. $dlerr Current version was left unchanged." >> $logfile
              sendmessage 1 "TAILMON update refused" "$dlerr"
          else
            verdirection=$(vercompare "$serverver" "$localver")
            if [ "$verdirection" = "lt" ]; then
              if [ "$track" = "1" ]; then tracklabel="Beta"; else tracklabel="Stable"; fi
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Installed TAILMON v$localver did not match the configured $tracklabel track -- corrected to v$serverver" >> $logfile
            else
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Successfully autoupdated TAILMON from v$localver to v$serverver" >> $logfile
            fi
            sendmessage 0 "TAILMON Script Successfully Updated" $localver $serverver $verdirection
            echo > /jffs/addons/tailmon.d/updated.txt
          fi
      else
        printf "\33[2K\r"
        printf "${CGreen}\r[Local TAILMON Version is the Latest Available]\n"
        echo -e "${CClear}"
        sleep 1
      fi
      sleep 1
  fi

  if [ "$updatets" -eq 1 ] || [ "$updatets" -eq 2 ]
    then
      local tsupstream tsinstalledver
      set --
      if [ "$updatets" -eq 2 ]; then set -- --track=unstable; fi
      printf "\33[2K\r"
      printf "${CGreen}\r[Checking Local Tailscale Version]"
      sleep 1

      # Checking for local Tailscale version
      echo $(tailscale version | awk 'NR==1 {print $1}') > /jffs/addons/tailmon.d/localtsver.txt
      localtsverchk=$?
      if [ $localtsverchk -ne 0 ]
        then
          printf "\33[2K\r"
          printf "${CGreen}\r[Unable to Determine Local Tailscale Version...Exiting]\n"
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Unable to determine local Tailscale version -- please check your installation. Autoupdate exiting." >> $logfile
          echo -e "${CClear}"
          sleep 2
          rm -f /jffs/addons/tailmon.d/updating.txt >/dev/null 2>&1
          exit 1
      fi
      sleep 1

      printf "\33[2K\r"
      printf "${CGreen}\r[Checking Official Tailscale Version]"
      sleep 1

      # Checking for upstream Tailscale version
      if tsupstream=$(tailscale version --upstream "$@"); then
          tsupstream=$(printf '%s\n' "$tsupstream" | awk '/^[[:space:]]*upstream: / {print $2; exit}')
      else
          tsupstream=""
      fi
      if [ -z "$tsupstream" ]
        then
          printf "\33[2K\r"
          printf "${CGreen}\r[Unable to Determine Official Tailscale Version...Exiting]\n"
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Unable to determine Official Tailscale version -- please check your installation/internet connection. Autoupdate exiting." >> $logfile
          echo -e "${CClear}"
          sendmessage 1 "Unable to reach Tailscale repository"
          sleep 1
          rm -f /jffs/addons/tailmon.d/updating.txt >/dev/null 2>&1
          exit 1
      fi
      sleep 1

      printf "\33[2K\r"
      printf "${CGreen}\r[Comparing Tailscale Versions]"
      sleep 1

      # Check differences in version and download if newer official version is present
      localtsver=$(cat "/jffs/addons/tailmon.d/localtsver.txt")
      servertsver="$tsupstream"
      printf '%s\n' "$servertsver" > /jffs/addons/tailmon.d/tsversion.txt
      if [ "$localtsver" != "$servertsver" ] &&
         { [ "$updatets" -ne 2 ] || { [ -n "$localtsver" ] && [ "$(vercompare "$localtsver" "$servertsver")" = "lt" ]; }; }
        then
          printf "\33[2K\r"
          printf "${CGreen}\r[Downloading New Tailscale Binary v$servertsver]\n"
          echo -e "${CClear}"
          sleep 1
          tailscale update --yes "$@"
          officialtsver=$?
          tsinstalledver=$(tailscale version 2>/dev/null | awk 'NR == 1 {print $1}')
          # Tailscale can return an error after updating both binaries, as it can't restart an Entware service
          if [ $officialtsver -ne 0 ] && [ -n "$localtsver" ] && [ -n "$tsinstalledver" ] && [ "$tsinstalledver" != "$localtsver" ]
            then
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - WARNING: Tailscale update returned an error, but the binary changed from v$localtsver to v$tsinstalledver. Continuing." >> $logfile
              officialtsver=0
          fi
          if [ $officialtsver -ne 0 ]
            then
              printf "\33[2K\r"
              printf "${CGreen}\r[Unable to Download Tailscale Binary...Exiting]\n"
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Unable to download Tailscale Binary - please check your installation/internet connection." >> $logfile
              echo -e "${CClear}"
              sendmessage 1 "Unable to reach Tailscale repository"
              sleep 1
              rm -f /jffs/addons/tailmon.d/updating.txt >/dev/null 2>&1
              exit 1
          fi
          if [ "$updatets" -eq 2 ]; then
              if [ "$tsinstalledver" = "$localtsver" ]; then
                  rm -f /jffs/addons/tailmon.d/updating.txt
                  return 0
              fi
          fi
          echo ""
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Successfully autoupdated Tailscale Binary from v$localtsver to v$servertsver" >> $logfile
          sendmessage 0 "Tailscale Successfully Updated" $localtsver $servertsver

          # Upon a successful update, restart Tailscale services
          echo ""; echo ""
          printf "\33[2K\r"
          printf "${CGreen}\r[Restarting Tailscale Service/Connection]\n"
          echo -e "${CClear}"
          sleep 1

          tsdown
          stopts

          #make mods to the S06tailscaled service for Userspace mode
          if [ "$tsoperatingmode" == "Userspace" ]; then
            applyuserspacemode
          #make mods to the S06tailscaled service for Kernel mode
          elif [ "$tsoperatingmode" == "Kernel" ]; then
            applykernelmode
          #make mods to the S06tailscaled service for Custom mode
          elif [ "$tsoperatingmode" == "Custom" ]; then
            applycustomchanges
          fi

          startts
          tsup

          echo ""
          printf "\33[2K\r"
          printf "${CGreen}\r[Tailscale Service/Connection Successfully Restarted]\n"
          echo -e "${CClear}"
          sleep 1
          printf "\33[2K\r"
          printf "${CGreen}\r[Autoupdate Completed]\n"
          echo -e "${CClear}"
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Autoupdate completed $auresult." >> $logfile
          sleep 1
          rm -f /jffs/addons/tailmon.d/updating.txt >/dev/null 2>&1
          exit 0

      else
        printf "\33[2K\r"
        printf "${CGreen}\r[Local Tailscale Version is the Latest Available...Exiting]\n"
        echo -e "${CClear}"
        sleep 1

      fi
  fi

  printf "\33[2K\r"
  printf "${CGreen}\r[Autoupdate Completed]\n"
  echo -e "${CClear}"
  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Autoupdate completed $auresult." >> $logfile
  sleep 1
  rm -f /jffs/addons/tailmon.d/updating.txt >/dev/null 2>&1
  exit 0

}

# -------------------------------------------------------------------------------------------------------------------------
# Force Downgrade Tailscale Binary update

check_url()
{
    # Using curl to check for a valid version archive
    curl -s --head --fail "$1" >/dev/null 2>&1
}

tsdowngrade()
{

  printf "\33[2K\r"
  printf "${CGreen}\r[Downgrading Tailscale Binary]"
  sleep 1
  echo ""; echo ""
  echo -e "${CGreen}Messages:${CClear}"

  while true; do
    # Prompt the user for the Tailscale version.
    echo ""
    printf "Please enter the Tailscale version to downgrade to (ex: 1.84.0, e=Exit): "
    read -r TS_VERSION

    if [ -z "$TS_VERSION" ]; then
      echo ""
      echo -e "${CRed}No version entered. Please try again.${CClear}"
      echo ""
      continue
    elif [ "$TS_VERSION" = "e" ]; then
      echo ""
      echo -e "${CClear}[Exiting]"
      sleep 1
      return
    fi

    echo ""
    echo -e "${CClear}Are you downgrading to a Tailscale Beta Version? (y=Beta, n=Stable)?"
    TS_BETA=0
    if promptyn "[y/n]: "
      then
      TS_BETA=1
    fi

    # Determine system architecture to build the correct download URL.
    ARCH=$(uname -m)
    case $ARCH in
      "aarch64" | "arm64")
        TS_ARCH="arm64"
        ;;
      "armv7l")
        TS_ARCH="arm"
        ;;
      *)
        echo ""; echo ""
        echo -e "${CRed}Not sure how you did it, but you're running an unsupported architecture: $ARCH ${CClear}"
        sleep 2
        exit 1
        ;;
    esac

    # Construct the download URL.
    if [ "$TS_BETA" -eq 1 ]; then
       DOWNLOAD_URL="https://pkgs.tailscale.com/unstable/tailscale_${TS_VERSION}_${TS_ARCH}.tgz"
    else
       DOWNLOAD_URL="https://pkgs.tailscale.com/stable/tailscale_${TS_VERSION}_${TS_ARCH}.tgz"
    fi

    # Validate the version by checking if the URL is reachable.
    echo ""; echo ""
    echo -e "${CGreen}Verifying version:${CClear} $TS_VERSION ${CGreen}for architecture:${CClear} $TS_ARCH"
    echo ""
    if ! check_url "$DOWNLOAD_URL"; then
      echo -e "------------------------------------------------------------------"
      echo -e "${CRed}Error: Invalid version or version not found for your architecture.${CClear}"
      echo -e "URL checked: $DOWNLOAD_URL"
      echo -e "Please check the version number and try again."
      echo -e "------------------------------------------------------------------"
      continue # Go back to the start of the loop
    fi

    echo -e "${CGreen}Version is valid. Proceeding with download...${CClear}"
    echo ""

    # Define file paths
    TMP_DIR="/tmp"
    DOWNLOAD_PATH="$TMP_DIR/tailscale_${TS_VERSION}_${TS_ARCH}.tgz"
    EXTRACT_DIR="$TMP_DIR/tailscale_${TS_VERSION}_${TS_ARCH}"
    DEST_DIR="/opt/bin"

    # Download the package to the /tmp folder.
    echo -e "${CGreen}Downloading from:${CClear} $DOWNLOAD_URL"
    echo ""
    if ! curl -L -o "$DOWNLOAD_PATH" "$DOWNLOAD_URL"; then
      echo ""
      echo -e "${CRed}Error: Download failed. Please check your internet connection.${CClear}"
      continue
    fi

    echo ""
    echo -e "${CGreen}Download complete.${CClear}"
    echo ""

    # Extract the 'tailscale' and 'tailscaled' binaries.
    echo -e "${CGreen}Extracting Tailscale binaries to:${CClear} $TMP_DIR"
    echo ""

    # Extract the whole archive and then find our files.
    if ! tar -xzf "$DOWNLOAD_PATH" -C "$TMP_DIR"; then
      echo -e "${CRed}Error: Extraction failed.${CClear}"
      rm -f "$DOWNLOAD_PATH" # Clean up failed download
      continue
    fi

    # The extracted files should be inside a directory like /tmp/tailscale_1.84.0
    SOURCE_TAILSCALE="$EXTRACT_DIR/tailscale"
    SOURCE_TAILSCALED="$EXTRACT_DIR/tailscaled"

    # Verify that the binaries were extracted
    if [ ! -f "$SOURCE_TAILSCALE" ] || [ ! -f "$SOURCE_TAILSCALED" ]; then
      echo -e "${CRed}Error: The required binaries 'tailscale' or 'tailscaled' were not found in the archive.${CClear}"
      # Clean up
      rm -f "$DOWNLOAD_PATH"
      rm -rf "$EXTRACT_DIR"
      continue
    fi

    echo -e "${CGreen}Extraction successful.${CClear}"
    echo ""

    # Check if the destination directory exists.
    if [ ! -d "$DEST_DIR" ]; then
      echo -e "{$CRed}Destination directory${CClear} $DEST_DIR {$CRed}does not exist. Please install Entware...${CClear}"
      exit 1
    fi

    # Stop any running Tailscale serices
    echo -e "${CGreen}Stopping current Tailscale Service and Connection...${CClear}"
    echo ""

    tsdown
    stopts

    # Delete the existing files if they exist.
    echo -e "${CGreen}Removing current Tailscale versions from${CClear} $DEST_DIR..."
    echo ""
    rm -f "$DEST_DIR/tailscale"
    rm -f "$DEST_DIR/tailscaled"

    # Move the two extracted files to /opt/bin.
    echo -e "${CGreen}Moving downloaded Tailscale binaries to${CClear} $DEST_DIR..."
    echo ""
    if ! mv "$SOURCE_TAILSCALE" "$DEST_DIR/"; then
      echo -e "${CRed}Error moving tailscale binary.${CClear}"
      # Clean up
      rm -f "$DOWNLOAD_PATH"
      rm -rf "$EXTRACT_DIR"
      continue
    fi
    if ! mv "$SOURCE_TAILSCALED" "$DEST_DIR/"; then
      echo -e "${CRed}Error moving tailscaled binary.${CClear}"
      # Clean up
      rm -f "$DOWNLOAD_PATH"
      rm -rf "$EXTRACT_DIR"
      continue
    fi

    # Make them both executable.
    echo -e "${CGreen}Setting Tailscale permissions...${CClear}"
    echo ""
    chmod 755 "$DEST_DIR/tailscale"
    chmod 755 "$DEST_DIR/tailscaled"

    echo -e "${CGreen}Tailscale has been successfully updated to${CClear} $TS_VERSION ${CGreen}and installed to${CClear} $DEST_DIR."
    echo ""

    # Clean up the downloaded archive and extracted folder
    echo -e "${CGreen}Cleaning up temporary files...${CClear}"
    echo ""
    rm -f "$DOWNLOAD_PATH"
    rm -rf "$EXTRACT_DIR"

    # Exit the loop on success
    break
  done

  echo -e "${CClear}Restart Tailscale using downgraded version $TS_VERSION?"
  if promptyn "[y/n]: "
    then
    echo ""; echo ""
    restarttsc
  fi

  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale binaries successfully updated to $TS_VERSION" >> $logfile
  resettimer=1
}

# -------------------------------------------------------------------------------------------------------------------------
# schedulevpnreset lets you enable and set a time for a scheduled daily vpn reset

# Modified by Martinski W. [2024-Oct-06]
scheduleautoupdates()
{

while true
do
  clear
  echo -e "${InvGreen} ${InvDkGray}${CWhite} TAILMON Autoupdate Scheduler                                                          ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Please indicate below if you would like to enable and schedule a daily autoupdate CRON"
  echo -e "${InvGreen} ${CClear} job. This can check for both TAILMON and Tailscale updates. Please NOTE: Autoupdate"
  echo -e "${InvGreen} ${CClear} can follow the current or Beta release track for the Tailscale binary."
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} (Autoupdate Default = Disabled)"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Use the corresponding ${CGreen}()${CClear} key to enable/disable autoupdates:${CClear}"
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"

  if [ "$updatetm" == "1" ]; then updatetmdisp="${CGreen}Enabled${CCyan}"; else updatetm=0; updatetmdisp="${CRed}Disabled${CCyan}"; fi
  case "$updatets" in
    1) updatetsdisp="${CGreen}Current track${CCyan}" ;;
    2) updatetsdisp="${CGreen}Beta${CCyan}" ;;
    *) updatets=0; updatetsdisp="${CRed}Disabled${CCyan}" ;;
  esac

  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}Autoupdate TAILMON Script  ${CClear} ${CGreen}(1)   -${CClear} $updatetmdisp${CClear}"
  echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}Autoupdate Tailscale Binary${CClear} ${CGreen}(2)   -${CClear} $updatetsdisp${CClear}"
  echo -e "${InvGreen} ${CClear}"
  if [ "$schedule" = "0" ]
  then
     echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}Enable Autoupdate Schedule ${CClear} ${CGreen}(Y/N) - ${CRed}Disabled${CClear}"
  elif [ "$schedule" = "1" ]
  then
     schedhrs="$(awk "BEGIN {printf \"%02.f\",${schedulehrs}}")"
     schedmin="$(awk "BEGIN {printf \"%02.f\",${schedulemin}}")"
     schedtime="${CGreen}$schedhrs:$schedmin${CClear}"
     echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}Enable Autoupdate Schedule ${CClear} ${CGreen}(Y/N) - Enabled, Daily @ $schedtime${CClear}"
  fi
  echo ""
  read -p "Please select? (1-2, n=Disable Schedule, y=Enable Schedule, e=Exit): " newSchedule
    case $newSchedule in
      1) if [ "$updatetm" == "0" ]; then updatetm=1; updatetmdisp="${CGreen}Enabled${CCyan}"; elif [ "$updatetm" == "1" ]; then updatetm=0; updatetmdisp="${CRed}Disabled${CCyan}"; fi; saveconfig;;

      2) case "$updatets" in
           0) updatets=1 ;;
           1) updatets=2 ;;
           *) updatets=0 ;;
         esac
         saveconfig;;

      [Nn])
          schedule=0
          if [ -f /jffs/scripts/services-start ]
          then
            sed -i -e '/RunTAILMONcheck/d' /jffs/scripts/services-start
            cru d RunTAILMONcheck
            schedulehrs=1
            schedulemin=0
            echo ""
            echo -e "${CGreen}[Modifiying SERVICES-START file]..."
            sleep 2
            echo ""
            echo -e "${CGreen}[Modifying CRON jobs]..."
            sleep 2
            echo -e "$(date +'%b %d %Y %X') $(_GetLAN_HostName_) TAILMON[$$] - INFO: Autoupdate Scheduled Check Disabled" >> $logfile
            saveconfig
          fi
      ;;

      [Yy])
          schedule=1
          echo ""
          echo -e "${InvGreen} ${InvDkGray}${CWhite} Select CRON Job Time                                                                  ${CClear}"
          echo -e "${InvGreen} ${CClear}"
          echo -e "${InvGreen} ${CClear} Please indicate below what time you would like to schedule a daily Autoupdate CRON"
          echo -e "${InvGreen} ${CClear} job. (Default = 1 hr, 0 min = 01:00 = 1:00am)"
          echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
          echo
          read -p 'Schedule HOURS [0-23]?: ' newScheduleHrs
          if [ -z "$newScheduleHrs" ]
          then
              if _ValidateCronJobHour_ "$schedulehrs"
              then scheduleHrsOK=true
              else scheduleHrsOK=false
              fi
          elif _ValidateCronJobHour_ "$newScheduleHrs"
          then
              scheduleHrsOK=true
              schedulehrs="$newScheduleHrs"
          else
              scheduleHrsOK=false
              schedulehrs="${schedulehrs:=1}"
              printf "${CRed}*ERROR*: INVALID Entry.${CClear}\n\n"
          fi
          read -p 'Schedule MINUTES [0-59]?: ' newScheduleMins
          if [ -z "$newScheduleMins" ]
          then
              if _ValidateCronJobMinute_ "$schedulemin"
              then scheduleMinsOK=true
              else scheduleMinsOK=false
              fi
          elif _ValidateCronJobMinute_ "$newScheduleMins"
          then
              scheduleMinsOK=true
              schedulemin="$newScheduleMins"
          else
              scheduleMinsOK=false
              schedulemin="${schedulemin:=0}"
              printf "${CRed}*ERROR*: INVALID Entry.${CClear}\n"
          fi
          if ! "$scheduleHrsOK" || ! "$scheduleMinsOK"
          then
              doResetSave=false
              if ! "$scheduleHrsOK" && ! _ValidateCronJobHour_ "$schedulehrs"
              then schedulehrs=1 ; doResetSave=true
              fi
              if ! "$scheduleMinsOK" && ! _ValidateCronJobMinute_ "$schedulemin"
              then schedulemin=0 ; doResetSave=true
              fi
              if "$doResetSave"
              then
                  schedule=0
                  saveconfig
                  printf "\n${CRed}INVALID input found. Resetting values.${CClear}\n\n"
              else
                  printf "\n${CRed}INVALID input found. No changes made.${CClear}\n\n"
              fi
              echo -e "${CClear}[Exiting]"
              timer="$timerloop"
              sleep 3
              break
          fi
          echo
          echo -e "${CGreen}[Modifying SERVICES-START file]..."
          sleep 2

          if [ ! -s /jffs/scripts/services-start ]
          then
            echo "#!/bin/sh" > /jffs/scripts/services-start
            echo "" >> /jffs/scripts/services-start
            chmod 755 /jffs/scripts/services-start
          elif ! head -n 1 /jffs/scripts/services-start | grep -q '^#!'
          then
            # Earlier versions created this file without its first line
            sed -i '1 i #!/bin/sh' /jffs/scripts/services-start
          fi

          #delete and re-add in case it already exists and there's a time change
          sed -i -e '/RunTAILMONcheck/d' /jffs/scripts/services-start
          cru d RunTAILMONcheck
          echo 'cru a RunTAILMONcheck "'"$schedulemin $schedulehrs * * * sh /jffs/scripts/tailmon.sh -autoupdate"'"' >> /jffs/scripts/services-start
          cru a RunTAILMONcheck "$schedulemin $schedulehrs * * * sh /jffs/scripts/tailmon.sh -autoupdate"

          echo
          echo -e "${CGreen}[Modifying CRON jobs]..."
          sleep 2
          echo -e "$(date +'%b %d %Y %X') $(_GetLAN_HostName_) TAILMON[$$] - INFO: Autoupdate Scheduled Check Enabled" >> $logfile
          saveconfig
      ;;

      [Ee])
          echo ; echo -e "${CClear}[Exiting]"
          sleep 2
          saveconfig
          return
      ;;

    esac
done
}

# Added by Martinski W. [2024-Oct-06]
_ValidateCronJobHour_()
{
   if [ $# -eq 0 ] || [ -z "$1" ] ; then return 1 ; fi
   if echo "$1" | grep -qE "^(0|[1-9][0-9]?)$" && \
      [ "$1" -ge 0 ] && [ "$1" -lt 24 ]
   then return 0 ; else return 1 ; fi
}

_ValidateCronJobMinute_()
{
    if [ $# -eq 0 ] || [ -z "$1" ] ; then return 1 ; fi
    if echo "$1" | grep -qE "^(0|[1-9][0-9]?)$" && \
       [ "$1" -ge 0 ] && [ "$1" -lt 60 ]
    then return 0 ; else return 1 ; fi
}

# Added by Martinski W. [2024-Oct-05]
_SetLAN_HostName_()
{
   [ -z "${LAN_HostName:+xSETx}" ] && \
   LAN_HostName="$($timeoutcmd$timeoutsec nvram get lan_hostname)"
}

_GetLAN_HostName_()
{ _SetLAN_HostName_ ; echo "$LAN_HostName" ; }

# -------------------------------------------------------------------------------------------------------------------------
# autostart lets you enable the ability for tailmon to autostart after a router reboot

autostart()
{
while true; do
  clear
  echo -e "${InvGreen} ${InvDkGray}${CWhite} Reboot Protection                                                                     ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Please indicate below if you would like to enable TAILMON to autostart after a"
  echo -e "${InvGreen} ${CClear} router reboot. This will ensure continued, uninterrupted Tailscale monitoring."
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} (Default = Disabled)"
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo -e "${InvGreen} ${CClear}"
  if [ "$autostart" == "0" ]; then
    echo -e "${InvGreen} ${CClear} Current: ${CRed}Disabled${CClear}"
  elif [ "$autostart" == "1" ]; then
    echo -e "${InvGreen} ${CClear} Current: ${CGreen}Enabled${CClear}"
  fi
  echo ""
  read -p 'Enable Reboot Protection? (0=No, 1=Yes, e=Exit): ' autostart1

  case "$autostart1" in
    0|"") autostart=0 ;; # Using default value on enter keypress
    1) autostart=1 ;;
    [Ee]) timer=$timerloop; break ;;
    *) continue ;;
  esac

  if [ "$autostart" == "0" ]; then

    if [ -f /jffs/scripts/post-mount ]; then
      sed -i -e '/tailmon.sh -screen/d' /jffs/scripts/post-mount
      echo ""
      echo -e "${CGreen}[Modifying POST-MOUNT file]..."
    fi
    echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Reboot Protection Disabled" >> $logfile
    saveconfig
    sleep 1
    timer=$timerloop
    break

  elif [ "$autostart" == "1" ]; then

    if [ -f /jffs/scripts/post-mount ]; then

      if ! grep -q -F "(sleep 30 && /jffs/scripts/tailmon.sh -screen) & # Added by tailmon" /jffs/scripts/post-mount; then
        echo "(sleep 30 && /jffs/scripts/tailmon.sh -screen) & # Added by tailmon" >> /jffs/scripts/post-mount
        autostart=1
        echo ""
        echo -e "${CGreen}[Modifying POST-MOUNT file]..."
        echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Reboot Protection Enabled" >> $logfile
        saveconfig
        sleep 1
        timer=$timerloop
        break
      else
        autostart=1
        saveconfig
        sleep 1
      fi

    else
      echo "#!/bin/sh" > /jffs/scripts/post-mount
      echo "" >> /jffs/scripts/post-mount
      echo "(sleep 30 && /jffs/scripts/tailmon.sh -screen) & # Added by tailmon" >> /jffs/scripts/post-mount
      chmod 755 /jffs/scripts/post-mount
      autostart=1
      echo ""
      echo -e "${CGreen}[Modifying POST-MOUNT file]..."
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Reboot Protection Enabled" >> $logfile
      saveconfig
      sleep 1
      timer=$timerloop
      break
    fi

  fi

done
}

# -------------------------------------------------------------------------------------------------------------------------
# timerloopconfig lets you configure how long you want the timer cycle to last between tailscale checks

timerloopconfig()
{
while true; do
  clear
  echo -e "${InvGreen} ${InvDkGray}${CWhite} Timer Loop Configuration                                                              ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Please indicate how long the timer cycle should take between Tailscale Service and.${CClear}"
  echo -e "${InvGreen} ${CClear} Connection checks."
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} (Default = 60 seconds)${CClear}"
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Current: ${CGreen}$timerloop sec${CClear}"
  echo ""
  read -p "Please enter value (1-999)? (e=Exit): " EnterTimerLoop
  case $EnterTimerLoop in
    [1-9])
      timerloop=$EnterTimerLoop
      saveconfig
      timer=$timerloop
    ;;

    [1-9][0-9])
      timerloop=$EnterTimerLoop
      saveconfig
      timer=$timerloop
    ;;

    [1-9][0-9][0-9])
      timerloop=$EnterTimerLoop
      saveconfig
      timer=$timerloop
    ;;

    *)
      echo ""
      echo -e "${CClear}[Exiting]"
      timer=$timerloop
      break
    ;;
  esac

done
}

# -------------------------------------------------------------------------------------------------------------------------
# customconfig lets you edit the args and settings for tailscale

customconfig()
{
restartts=0
while true; do
  clear
  echo -e "${InvGreen} ${InvDkGray}${CWhite} Custom Tailscale Configuration                                                        ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} This functionality allows you to choose your own Tailscale ARGS, PREARGS and PRECMD${CClear}"
  echo -e "${InvGreen} ${CClear} entries, and allows you to modify the Tailscale connection commandline options.${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} ${CYellow}Proceed at your own risk!${CClear}"
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Current Operating Mode: ${CGreen}$tsoperatingmode${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Current values in Tailscale Service (/opt/etc/init.d/S06tailscaled):${CClear}"

  s06args=$(cat /opt/etc/init.d/S06tailscaled | grep ^ARGS= | cut -d '=' -f 2-) 2>/dev/null
  if [ -z "$s06args" ]; then
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(1)${CClear} ${CGreen}ARGS=\"\"${CClear}"
  else
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(1)${CClear} ${CGreen}ARGS=$s06args${CClear}"
  fi

  s06preargs=$(cat /opt/etc/init.d/S06tailscaled | grep ^PREARGS= | cut -d '=' -f 2-) 2>/dev/null
  if [ -z "$s06preargs" ]; then
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(2)${CClear} ${CGreen}PREARGS=\"\"${CClear}"
  else
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(2)${CClear} ${CGreen}PREARGS=$s06preargs${CClear}"
  fi

  s06precmd=$(cat /opt/etc/init.d/S06tailscaled | grep ^PRECMD= | cut -d '=' -f 2-) 2>/dev/null
  if [ -z "$s06precmd" ]; then
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(3)${CClear} ${CGreen}PRECMD=\"\"${CClear}"
  else
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(3)${CClear} ${CGreen}PRECMD=$s06precmd${CClear}"
  fi

  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Current custom values being used for Tailscale Connection commandline:${CClear}"

  if [ -z "$customcmdline" ]; then
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(4)${CClear} ${CGreen}CMD=\"\"${CClear}"
  else
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(4)${CClear} ${CGreen}CMD=\"$customcmdline\"${CClear}"
  fi

  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo ""
  read -p "Please enter item to modify (1-4)? (e=Exit): " EnterTimerLoop
  case $EnterTimerLoop in
    1)
      echo ""
      echo -e "${CClear}When entering a custom statement, please do not use quotes or other abnormal characters."
      echo -e "${CClear}Example: --tun=userspace-networking --state=/opt/var/tailscaled.state --statedir=/opt/var/lib/tailscale"
      echo ""
      read -p "Enter new ARGS= " EnterNewArgs
      tsoperatingmode="Custom"
      args=$EnterNewArgs
      args_regexp="$(s06escape "$args")"
      sed -i "s/^ARGS=.*/ARGS=\"$args_regexp\"/" "/opt/etc/init.d/S06tailscaled"
      saveconfig
      timer=$timerloop
      restartts=1
    ;;

    2)
      echo ""
      echo -e "${CClear}When entering a custom statement, please do not use quotes or other abnormal characters."
      echo -e "${CClear}Example: nohup"
      echo ""
      read -p "Enter new PREARGS= " EnterNewPreArgs
      tsoperatingmode="Custom"
      preargs=$EnterNewPreArgs
      preargs_regexp="$(s06escape "$preargs")"
      sed -i "s/^PREARGS=.*/PREARGS=\"$preargs_regexp\"/" "/opt/etc/init.d/S06tailscaled"
      saveconfig
      timer=$timerloop
      restartts=1

    ;;

    3)
      echo ""
      echo -e "${CClear}When entering a custom statement, please do not use quotes or other abnormal characters."
      echo -e "${CClear}Example: modprobe tun"
      echo ""
      read -p "Enter new PRECMD= " EnterNewPreCmd
      tsoperatingmode="Custom"
      precmd=$EnterNewPreCmd
      precmd_regexp="$(s06escape "$precmd")"

      if ! grep -q -F "PRECMD=" /opt/etc/init.d/S06tailscaled; then
        sed '5 i PRECMD=\"\"' /opt/etc/init.d/S06tailscaled > /opt/etc/init.d/S06tailscaled2
        rm -f /opt/etc/init.d/S06tailscaled
        mv /opt/etc/init.d/S06tailscaled2 /opt/etc/init.d/S06tailscaled
        chmod 755 /opt/etc/init.d/S06tailscaled
      fi
      sed -i "s/^PRECMD=.*/PRECMD=\"$precmd_regexp\"/" "/opt/etc/init.d/S06tailscaled"

      saveconfig
      timer=$timerloop
      restartts=1
    ;;

    4)
      echo ""
      echo -e "${CClear}When entering a custom statement, please do not use quotes or other abnormal characters."
      echo -e "${CClear}Example: --advertise-exit-node --advertise-routes=192.168.50.0/24,192.168.87.0/24"
      echo ""
      read -p "Enter new Commandline Options: " EnterNewCmdOptions
      tsoperatingmode="Custom"
      if [ "$EnterNewCmdOptions" != "$customcmdline" ]; then tsresetup=1; fi
      customcmdline=$EnterNewCmdOptions
      saveconfig
      timer=$timerloop
      restartts=1
    ;;

    *)

      if [ -f "/opt/bin/tailscale" ]; then
        if [ $restartts -eq 1 ]; then
          echo ""
          echo -e "Changing custom configuration options will require a restart of Tailscale. Restart now?"
          if promptyn "[y/n]: "
            then
            echo ""
            echo -e "\n${CGreen}Restarting Tailscale Service and Connection...${CClear}"
            echo ""

            tsdown
            stopts
            startts
            tsup

          fi
        fi
      fi
      echo ""
      echo -e "${CClear}[Exiting]"
      timer=$timerloop
      break
    ;;
  esac

done
}

# -------------------------------------------------------------------------------------------------------------------------
# operating mode lets the user choose between userspace and kernel modes of operation

operatingmode()
{
restartts=0
while true; do
  clear
  echo -e "${InvGreen} ${InvDkGray}${CWhite} Operating Mode Configuration                                                          ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Tailscale has 2 main modes of operation: 'Userspace' and 'Kernel' mode. By default,${CClear}"
  echo -e "${InvGreen} ${CClear} the installer will configure Tailscale to operate in 'Userspace' mode, but in the${CClear}"
  echo -e "${InvGreen} ${CClear} end, should not make much difference performance-wise based on the hardware available${CClear}"
  echo -e "${InvGreen} ${CClear} in our routers. More info below:${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} In general, kernel mode (and thus only Linux, for now) should be used for heavily${CClear}"
  echo -e "${InvGreen} ${CClear} used subnet routers, where 'heavy' is some combination of number of users, number${CClear}"
  echo -e "${InvGreen} ${CClear} of flows, bandwidth. The userspace mode should be more than sufficient for smaller${CClear}"
  echo -e "${InvGreen} ${CClear} numbers of users or low bandwidth. Even though Tailscale's userspace subnet routing${CClear}"
  echo -e "${InvGreen} ${CClear} is not as optimized as the Linux kernel, it makes up for it slightly in being able${CClear}"
  echo -e "${InvGreen} ${CClear} to avoid some context switches to the kernel.${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} A 3rd option (Custom) is also available, that allows you to enter your own custom${CClear}"
  echo -e "${InvGreen} ${CClear} settings for the ARGS, PREARGS, PRECMD and Tailscale Commandline. ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear}${CYellow} NOTE: TAILMON will apply changes to modes after hitting the (e)xit key. If 'Custom'${CClear}"
  echo -e "${InvGreen} ${CClear}${CYellow} operating mode is chosen, you will be presented with the option to edit custom${CClear}"
  echo -e "${InvGreen} ${CClear}${CYellow} Tailscale settings after changes have been applied.${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} (Default = Userspace Mode)${CClear}"
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Current: ${CGreen}$tsoperatingmode${CClear}"
  echo ""
  read -p "Please enter value (1=Userspace, 2=Kernel, 3=Custom)? (e=Exit/Apply Changes): " EnterOperatingMode
  case $EnterOperatingMode in
    1)
      if [ "$tsoperatingmode" != "Userspace" ]; then restartts=1; fi
      if [ "$tsoperatingmode" == "Custom" ]; then tsresetup=1; fi
      echo -e "\n${CGreen}[Userspace Operating Mode Selected]"
      sleep 1
      tsoperatingmode="Userspace"
      precmd=""
      args="--tun=userspace-networking --state=/opt/var/tailscaled.state --statedir=/opt/var/lib/tailscale"
      preargs="nohup"
      customcmdline=""
      saveconfig
      timer=$timerloop
    ;;

    2)
      if [ "$tsoperatingmode" != "Kernel" ]; then restartts=1; fi
      if [ "$tsoperatingmode" == "Custom" ]; then tsresetup=1; fi
      echo -e "\n${CGreen}[Kernel Operating Mode Selected]"
      sleep 1
      tsoperatingmode="Kernel"
      precmd="modprobe tun"
      args="--state=/opt/var/tailscaled.state --statedir=/opt/var/lib/tailscale"
      preargs="nohup"
      customcmdline=""
      saveconfig
      timer=$timerloop
    ;;

    3)
      if [ "$tsoperatingmode" == "Custom" ]; then
        # The user's own custom settings are already in use, so leave them alone
        echo -e "\n${CGreen}[Custom Operating Mode Already Selected - Keeping Current Custom Settings]"
        sleep 1
      else
        restartts=1
        tsresetup=1
        echo -e "\n${CGreen}[Custom Operating Mode Selected]"
        sleep 1
        tsoperatingmode="Custom"
        precmd="modprobe tun"
        args="--state=/opt/var/tailscaled.state --statedir=/opt/var/lib/tailscale"
        preargs="nohup"
        if [ $exitnode -eq 1 ]; then exitnodecmd="--advertise-exit-node "; else exitnodecmd=""; fi
        if [ $advroutes -eq 1 ]; then advroutescmd="--advertise-routes=$routes"; else advroutescmd=""; fi
        customcmdline="$exitnodecmd$advroutescmd"
        saveconfig
        timer=$timerloop
      fi
    ;;

    *)

      if [ -f "/opt/bin/tailscale" ]; then
        if [ $restartts -eq 1 ]; then
          echo ""
          echo -e "Changing operating modes will require a restart of Tailscale. Restart now?"
          if promptyn "[y/n]: "
            then
            echo ""
            echo -e "\n${CGreen}Restarting Tailscale Service and Connection...${CClear}"
            echo ""

            tsdown
            stopts

            #make mods to the S06tailscaled service for Userspace mode
            if [ "$tsoperatingmode" == "Userspace" ]; then
              applyuserspacemode

            #make mods to the S06tailscaled service for Kernel mode
            elif [ "$tsoperatingmode" == "Kernel" ]; then
              applykernelmode

            #make mods to the S06tailscaled service for Custom mode
            elif [ "$tsoperatingmode" == "Custom" ]; then
              applycustommode
            fi

            startts
            tsup

            if [ "$tsoperatingmode" == "Custom" ]; then
              echo ""
              echo -e "Would you like to customize your Tailscale settings now?"
              if promptyn "[y/n]: "
              then
                customconfig
              fi
            fi

          fi

          echo ""
          echo -e "${CClear}[Exiting]"
          timer=$timerloop
          break

        else

          echo ""
          echo -e "${CClear}[Exiting]"
          timer=$timerloop
          break

        fi
      else
        echo ""
        echo -e "${CClear}[Exiting]"
        timer=$timerloop
        break
      fi
    ;;

  esac

done
}

# -------------------------------------------------------------------------------------------------------------------------
# applyuserspacemode applies the standard settings for the Userspace operating mode

applyuserspacemode()
{
  sed -i "s/^ARGS=.*/ARGS=\"--tun=userspace-networking\ --state=\/opt\/var\/tailscaled.state\ --statedir=\/opt\/var\/lib\/tailscale\"/" "/opt/etc/init.d/S06tailscaled"
  sed -i "s/^PREARGS=.*/PREARGS=\"nohup\"/" "/opt/etc/init.d/S06tailscaled"
  sed -i -e '/^PRECMD=/d' "/opt/etc/init.d/S06tailscaled"

  #remove firewall-start entry if found
  if [ -f /jffs/scripts/firewall-start ]; then

    if grep -q -F "if [ -x /opt/bin/tailscale ]; then tailscale down; tailscale up; fi" /jffs/scripts/firewall-start; then
      sed -i -e '/tailscale down/d' /jffs/scripts/firewall-start
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: firewall-start entries removed." >> $logfile
    fi

  fi
  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Userspace Mode settings have been applied." >> $logfile
}

# -------------------------------------------------------------------------------------------------------------------------
# applykernelmode applies the standard settings for the Kernel operating mode

applykernelmode()
{
  if ! grep -q -F "PRECMD=" /opt/etc/init.d/S06tailscaled; then
    sed '5 i PRECMD=\"modprobe tun\"' /opt/etc/init.d/S06tailscaled > /opt/etc/init.d/S06tailscaled2
    rm -f /opt/etc/init.d/S06tailscaled
    mv /opt/etc/init.d/S06tailscaled2 /opt/etc/init.d/S06tailscaled
    chmod 755 /opt/etc/init.d/S06tailscaled
  else
    sed -i "s/^PRECMD=.*/PRECMD=\"modprobe tun\"/" "/opt/etc/init.d/S06tailscaled"
  fi
  sed -i "s/^ARGS=.*/ARGS=\"--state=\/opt\/var\/tailscaled.state\ --statedir=\/opt\/var\/lib\/tailscale\"/" "/opt/etc/init.d/S06tailscaled"
  sed -i "s/^PREARGS=.*/PREARGS=\"nohup\"/" "/opt/etc/init.d/S06tailscaled"

  #modify/create firewall-start
  if [ -f /jffs/scripts/firewall-start ]; then

    if ! grep -q -F "if [ -x /opt/bin/tailscale ]; then tailscale down; tailscale up; fi" /jffs/scripts/firewall-start; then
      echo "if [ -x /opt/bin/tailscale ]; then tailscale down; tailscale up; fi # Added by TAILMON" >> /jffs/scripts/firewall-start
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: firewall-start entries created." >> $logfile
    fi

  else
    echo "#!/bin/sh" > /jffs/scripts/firewall-start
    echo "" >> /jffs/scripts/firewall-start
    echo "if [ -x /opt/bin/tailscale ]; then tailscale down; tailscale up; fi # Added by TAILMON" >> /jffs/scripts/firewall-start
    chmod 0755 /jffs/scripts/firewall-start
  fi
  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Kernel Mode settings have been applied." >> $logfile
}

# -------------------------------------------------------------------------------------------------------------------------
# applycustommode applies the standard settings for the Custom operating mode which initially mimics Kernel mode

applycustommode()
{
  if ! grep -q -F "PRECMD=" /opt/etc/init.d/S06tailscaled; then
    sed '5 i PRECMD=\"modprobe tun\"' /opt/etc/init.d/S06tailscaled > /opt/etc/init.d/S06tailscaled2
    rm -f /opt/etc/init.d/S06tailscaled
    mv /opt/etc/init.d/S06tailscaled2 /opt/etc/init.d/S06tailscaled
    chmod 755 /opt/etc/init.d/S06tailscaled
  else
    sed -i "s/^PRECMD=.*/PRECMD=\"modprobe tun\"/" "/opt/etc/init.d/S06tailscaled"
  fi
  sed -i "s/^ARGS=.*/ARGS=\"--state=\/opt\/var\/tailscaled.state\ --statedir=\/opt\/var\/lib\/tailscale\"/" "/opt/etc/init.d/S06tailscaled"
  sed -i "s/^PREARGS=.*/PREARGS=\"nohup\"/" "/opt/etc/init.d/S06tailscaled"

  #modify/create firewall-start
  if [ -f /jffs/scripts/firewall-start ]; then

    if ! grep -q -F "if [ -x /opt/bin/tailscale ]; then tailscale down; tailscale up; fi" /jffs/scripts/firewall-start; then
      echo "if [ -x /opt/bin/tailscale ]; then tailscale down; tailscale up; fi # Added by TAILMON" >> /jffs/scripts/firewall-start
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: firewall-start entries created." >> $logfile
    fi

  else
    echo "#!/bin/sh" > /jffs/scripts/firewall-start
    echo "" >> /jffs/scripts/firewall-start
    echo "if [ -x /opt/bin/tailscale ]; then tailscale down; tailscale up; fi # Added by TAILMON" >> /jffs/scripts/firewall-start
    chmod 0755 /jffs/scripts/firewall-start
  fi

  if [ $exitnode -eq 1 ]; then exitnodecmd="--advertise-exit-node "; else exitnodecmd=""; fi
  if [ $advroutes -eq 1 ]; then advroutescmd="--advertise-routes=$routes"; else advroutescmd=""; fi
  customcmdline="$exitnodecmd$advroutescmd"
  saveconfig

  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Custom Mode settings have been applied." >> $logfile
}

# -------------------------------------------------------------------------------------------------------------------------
# shellescape escapes a value, so that it reads back unchanged from between double quotes in a shell file

shellescape()
{
  printf '%s' "$1" | sed -e 's/[\\"$`]/\\&/g'
}

# -------------------------------------------------------------------------------------------------------------------------
# s06escape escapes a value in the same way, and for the sed command that writes it to S06tailscaled

s06escape()
{
  shellescape "$1" | sed -e 's/[\\/&]/\\&/g'
}

# -------------------------------------------------------------------------------------------------------------------------
# s06setting prints one setting from S06tailscaled, without its quotes

s06setting()
{
  sed -n "/^$1=/{s/^$1=//;s/^\"//;s/\"\$//;p;}" /opt/etc/init.d/S06tailscaled 2>/dev/null
}

# -------------------------------------------------------------------------------------------------------------------------
# s06state prints the settings to compare in each mode (Entware's own file already has the Kernel mode ARGS)

s06state()
{
  case "$tsoperatingmode" in
    Kernel) echo "$(s06setting ARGS)|$(s06setting PRECMD)" ;;
    Custom) echo "$(s06setting ARGS)|$(s06setting PRECMD)|$(s06setting PREARGS)" ;;
    *) s06setting ARGS ;;
  esac
}

# -------------------------------------------------------------------------------------------------------------------------
# applycustomchanges applies the custom settings for the Custom operating mode that may have been changed by the user

applycustomchanges()
{
  precmd_regexp="$(s06escape "$precmd")"
  if ! grep -q -F "PRECMD=" /opt/etc/init.d/S06tailscaled; then
    sed '5 i PRECMD=\"\"' /opt/etc/init.d/S06tailscaled > /opt/etc/init.d/S06tailscaled2
    rm -f /opt/etc/init.d/S06tailscaled
    mv /opt/etc/init.d/S06tailscaled2 /opt/etc/init.d/S06tailscaled
    chmod 755 /opt/etc/init.d/S06tailscaled
  fi
  sed -i "s/^PRECMD=.*/PRECMD=\"$precmd_regexp\"/" "/opt/etc/init.d/S06tailscaled"

  args_regexp="$(s06escape "$args")"
  sed -i "s/^ARGS=.*/ARGS=\"$args_regexp\"/" "/opt/etc/init.d/S06tailscaled"

  preargs_regexp="$(s06escape "$preargs")"
  sed -i "s/^PREARGS=.*/PREARGS=\"$preargs_regexp\"/" "/opt/etc/init.d/S06tailscaled"

  saveconfig
  timer=$timerloop
  restartts=1

  echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Custom Mode changes have been applied." >> $logfile
}

# -------------------------------------------------------------------------------------------------------------------------
# exitnodets provide a menu interface to allow for selection of router becoming an exitnode

exitnodets()
{
  clear
  exitnodedisp=$(booleantoyesno $exitnode)
  oldexitnode=$exitnode

  echo -e "${InvGreen} ${InvDkGray}${CWhite} Configure Router as Exit Node                                                         ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} A Tailscale Exit Node is a feature that lets you route all internet traffic,"
  echo -e "${InvGreen} ${CClear} including internet traffic from non-Tailscale devices, through a specific device"
  echo -e "${InvGreen} ${CClear} on your Tailscale network (known as a tailnet). The device routing your traffic"
  echo -e "${InvGreen} ${CClear} (this router) is called an 'exit node'. Please indicate below if you want to"
  echo -e "${InvGreen} ${CClear} enable this feature"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} (Default = No)"
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Current: ${CGreen}$exitnodedisp${CClear}"
  echo ""
  echo -e "Configure Router as Exit Node?"
  if promptyn "[y/n]: "
    then
      exitnode=1
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Device has been configured as Exit Node." >> $logfile
    else
      exitnode=0
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Exit Node configuration has been disabled." >> $logfile
  fi
  if [ "$exitnode" -ne "$oldexitnode" ]; then tsresetup=1; fi
  saveconfig
  timer=$timerloop

  if [ -f "/opt/bin/tailscale" ] && [ "$exitnode" -ne "$oldexitnode" ]; then
    echo ""
    echo -e "\nChanging exit node configuration options will require a restart of Tailscale. Restart now?"
    if promptyn "[y/n]: "
      then
      echo ""
      echo -e "\n${CGreen}Restarting Tailscale Service and Connection...${CClear}"
      echo ""

      tsdown
      stopts
      setipforwarding
      startts
      tsup
      echo ""
      read -rsp $'Press any key to continue...\n' -n1 key

    fi
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# advroutests provide a menu interface to allow for entry of advertised routes

advroutests()
{
  clear
  advroutesdisp=$(booleantoyesno $advroutes)
  oldadvroutes=$advroutes
  oldroutes=$routes

  echo -e "${InvGreen} ${InvDkGray}${CWhite} Advertise Routes on this Router                                                       ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Tailscale can act as a 'subnet router' that allow you to access multiple devices"
  echo -e "${InvGreen} ${CClear} located on your particular subnet through Tailscale. Subnet routers act as a"
  echo -e "${InvGreen} ${CClear} gateway, relaying traffic from your Tailscale network onto your physical subnet."
  echo -e "${InvGreen} ${CClear} If you need access to other devices, such as NAS, routers, computers, printers,"
  echo -e "${InvGreen} ${CClear} etc. without the need to install Tailscale software on them, it would be"
  echo -e "${InvGreen} ${CClear} recommended to enable this feature.  Please indicate your choice below."
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} (Default = Yes)"
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Current: ${CGreen}$advroutesdisp${CClear}"
  echo -e "${InvGreen} ${CClear} ROUTE(S): ${CGreen}$routes${CClear}"
  echo ""
  echo -e "Advertise Routes?"
  if promptyn "[y/n]: "
    then
      echo ""
      echo ""
      echo -e "${InvGreen} ${InvDkGray}${CWhite} Advertise Routes on this Router                                                       ${CClear}"
      echo -e "${InvGreen} ${CClear}"
      echo -e "${InvGreen} ${CClear} Please indicate what subnet you want to advertise to your Tailscale network."
      echo -e "${InvGreen} ${CClear} Typically, you would enter the current subnet of what your router is currently"
      echo -e "${InvGreen} ${CClear} configured for, ex: 192.168.50.0/24. Should you want to advertise multiple"
      echo -e "${InvGreen} ${CClear} subnets that are accessible by your router, comma-delimit them in this way:"
      echo -e "${InvGreen} ${CClear} 192.168.50.0/24,192.168.87.0/24,10.0.100.0/16"
      echo -e "${InvGreen} ${CClear}"
      echo -en "${InvGreen} ${CClear} (Default = "; echo -e "$(nvram get lan_ipaddr | cut -d"." -f1-3).0/24)"
      echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
      echo  ""
      read -p "Please enter valid IP4 subnet range? (e=Exit): " routeinput

      # exit with no changes
      if [ "$routeinput" == "e" ]; then
        echo -e "\n[Exiting]"
        sleep 1
        return
      fi

      if [ -z "$routeinput" ]; then
        routes=$(nvram get lan_ipaddr | cut -d"." -f1-3).0/24
      else
        routes=$routeinput
      fi
      advroutes=1
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Advertised routes enabled with routes=$routes." >> $logfile
  else
    advroutes=0
    routes=""
    echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Advertised routes disabled." >> $logfile
  fi
  if [ "$advroutes" -ne "$oldadvroutes" ] || [ "$routes" != "$oldroutes" ]; then tsresetup=1; fi
  saveconfig
  timer=$timerloop

  if [ -f "/opt/bin/tailscale" ] && { [ "$advroutes" -ne "$oldadvroutes" ] || [ "$routes" != "$oldroutes" ]; }; then
    echo ""
    echo -e "\nChanging advertised routes configuration options will require a restart of Tailscale. Restart now?"
    if promptyn "[y/n]: "
      then
      echo ""
      echo -e "\n${CGreen}Restarting Tailscale Service and Connection...${CClear}"
      echo ""

      tsdown
      stopts
      setipforwarding
      startts
      tsup
      echo ""
      read -rsp $'Press any key to continue...\n' -n1 key

    fi
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# accroutests provide a menu interface to allow for entry to accept linux routes

accroutests()
{
  clear
  accroutesdisp=$(booleantoyesno $accroutes)
  oldaccroutes=$accroutes

  echo -e "${InvGreen} ${InvDkGray}${CWhite} Accept Site-to-Site Functionality on this Router                                      ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Clients on Android, iOS, macOS, tvOS, and Windows automatically pick up your new"
  echo -e "${InvGreen} ${CClear} subnet routes. Only Linux clients using the --accept-routes flag discover the new"
  echo -e "${InvGreen} ${CClear} routes automatically because the default is to use only the Tailscale IP addresses."
  echo -e "${InvGreen} ${CClear} This option provides for the basic functionality to allow for site-to-site routing"
  echo -e "${InvGreen} ${CClear} and communication between networks. Advanced troubleshooting skills may be required"
  echo -e "${InvGreen} ${CClear} when enabling this option. Please indicate 'y' or 'n' below."
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} (Default = No)"
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Current: ${CGreen}$accroutesdisp${CClear}"
  echo ""
  echo -e "Accept Routes?"
  if promptyn "[y/n]: "
    then
      accroutes=1
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Accepted Linux routes enabled." >> $logfile
    else
      accroutes=0
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Accepted Linux routes disabled." >> $logfile
  fi
  if [ "$accroutes" -ne "$oldaccroutes" ]; then tsresetup=1; fi
  saveconfig
  timer=$timerloop

  if [ -f "/opt/bin/tailscale" ] && [ "$accroutes" -ne "$oldaccroutes" ]; then
    echo ""
    echo -e "\nChanging routing configuration options will require a restart of Tailscale. Restart now?"
    if promptyn "[y/n]: "
      then
      echo ""
      echo -e "\n${CGreen}Restarting Tailscale Service and Connection...${CClear}"
      echo ""

      tsdown
      stopts
      setipforwarding
      startts
      tsup
      echo ""
      read -rsp $'Press any key to continue...\n' -n1 key

    fi
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# sshts provides a menu interface to toggle the Tailscale SSH server (--ssh) on this router

sshts()
{
  clear
  sshenabledisp=$(booleantoyesno $sshenable)
  oldsshenable=$sshenable

  echo -e "${InvGreen} ${InvDkGray}${CWhite} Enable Tailscale SSH Server on this Router                                            ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Enabling this option adds the ${CGreen}--ssh${CClear} flag to the 'tailscale up' command, allowing"
  echo -e "${InvGreen} ${CClear} you to SSH into this router from other devices on your tailnet using your Tailscale-"
  echo -e "${InvGreen} ${CClear} managed identity (subject to your tailnet ACLs). Because --ssh is a non-default"
  echo -e "${InvGreen} ${CClear} setting, it must be present on every 'tailscale up' that TAILMON issues, otherwise"
  echo -e "${InvGreen} ${CClear} Tailscale refuses the command and the connection fails. Enabling this toggle makes"
  echo -e "${InvGreen} ${CClear} TAILMON include it every time. Please indicate 'y' or 'n' below."
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} (Default = No)"
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Current: ${CGreen}$sshenabledisp${CClear}"
  echo ""
  echo -e "Enable Tailscale SSH?"
  if promptyn "[y/n]: "
    then
      sshenable=1
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale SSH enabled." >> $logfile
    else
      sshenable=0
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Tailscale SSH disabled." >> $logfile
  fi
  if [ "$sshenable" -ne "$oldsshenable" ]; then tsresetup=1; fi
  saveconfig
  timer=$timerloop

  if [ -f "/opt/bin/tailscale" ] && [ "$sshenable" -ne "$oldsshenable" ]; then
    echo ""
    echo -e "\nChanging the SSH setting will require a restart of Tailscale. Restart now?"
    if promptyn "[y/n]: "
      then
      echo ""
      echo -e "\n${CGreen}Restarting Tailscale Service and Connection...${CClear}"
      echo ""

      tsdown
      stopts
      setipforwarding
      startts
      tsup
      echo ""
      read -rsp $'Press any key to continue...\n' -n1 key

    fi
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# amtmevents lets you pick success or failure amtm email notification selections

amtmevents()
{
while true; do
  clear
  echo -e "${InvGreen} ${InvDkGray}${CWhite} AMTM Email Notifications                                                              ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Please indicate if you would like TAILMON to send you email notifications for${CClear}"
  echo -e "${InvGreen} ${CClear} Tailscale service/connection failures, or successes, or both?  PLEASE NOTE: This${CClear}"
  echo -e "${InvGreen} ${CClear} does require that AMTM email has been set up successfully under AMTM -> em (email${CClear}"
  echo -e "${InvGreen} ${CClear} settings). Once you are able to send and receive test emails from AMTM, you may${CClear}"
  echo -e "${InvGreen} ${CClear} use this functionality in TAILMON. Additionally, this functionality will download${CClear}"
  echo -e "${InvGreen} ${CClear} an AMTM email interface library courtesey of @Martinsky, and will be located${CClear}"
  echo -e "${InvGreen} ${CClear} under a new common shared library folder called: /jffs/addons/shared-libs.${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Secondarily, you can choose to rate limit the rate at which emails are sent to${CClear}"
  echo -e "${InvGreen} ${CClear} your email account per hour. (0=Disabled, 1-9999)${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Use the corresponding ${CGreen}()${CClear} key to enable/disable email event notifications:${CClear}"
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"

  if [ "$amtmemailsuccess" == "1" ]; then amtmemailsuccessdisp="${CGreen}Y${CCyan}"; else amtmemailsuccess=0; amtmemailsuccessdisp="${CRed}N${CCyan}"; fi
  if [ "$amtmemailfailure" == "1" ]; then amtmemailfailuredisp="${CGreen}Y${CCyan}"; else amtmemailfailure=0; amtmemailfailuredisp="${CRed}N${CCyan}"; fi
  if [ "$ratelimit" = "0" ]; then ratelimitdisp="Disabled"; else ratelimitdisp=$ratelimit; fi
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}Tailscale Success Event Notifications${CClear} ${CGreen}(1) -${CClear} $amtmemailsuccessdisp${CClear}"
  echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}Tailscale Failure Event Notifications${CClear} ${CGreen}(2) -${CClear} $amtmemailfailuredisp${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}Tailscale Email Rate Limit (per hour)${CClear} ${CGreen}(r) - $ratelimitdisp${CClear}"
  echo ""
  read -p "Please select? (1-2, r=Set Email Rate Limit, t=Test Email, e=Exit): " SelectSlot
    case $SelectSlot in
      1) if [ "$amtmemailsuccess" == "0" ]; then amtmemailsuccess=1; amtmemailsuccessdisp="${CGreen}Y${CCyan}"; elif [ "$amtmemailsuccess" == "1" ]; then amtmemailsuccess=0; amtmemailsuccessdisp="${CRed}N${CCyan}"; saveconfig; fi;;
      2) if [ "$amtmemailfailure" == "0" ]; then amtmemailfailure=1; amtmemailfailuredisp="${CGreen}Y${CCyan}"; elif [ "$amtmemailfailure" == "1" ]; then amtmemailfailure=0; amtmemailfailuredisp="${CRed}N${CCyan}"; saveconfig; fi;;
      [Tt])
         if _ValidCEMLibrary_ "$CUSTOM_EMAIL_LIBFile"
           then
           . "$CUSTOM_EMAIL_LIBFile"

           if [ -z "${CEM_LIB_VERSION:+xSETx}" ] || \
             _CheckLibraryUpdates_CEM_ "$CUSTOM_EMAIL_LIBDir" quiet
             then
               _DownloadCEMLibraryFile_ "update"
           fi
           else
             _DownloadCEMLibraryFile_ "install"
         fi

         cemIsFormatHTML=true
         cemIsVerboseMode=true  ## true OR false ##
         emailBodyTitle="Testing Email Notification"
         emailSubject="TEST: TAILMON Email Notification"
         tmpEMailBodyFile="/tmp/var/tmp/tmpEMailBody_${scriptFileNTag}.$$.TXT"

         {
          printf "This is a <b>TEST</b> to check & verify if sending email notifications is working well from <b>TAILMON</b>.\n"
         } > "$tmpEMailBodyFile"

         _SendEMailNotification_ "TAILMON v$version" "$emailSubject" "$tmpEMailBodyFile" "$emailBodyTitle"

         echo ""
         echo ""
         read -rsp $'Press any key to acknowledge...\n' -n1 key
         ;;

      [Rr])
         echo ""
         read -p "Please enter new Email Rate Limit (per hour)? (0=disabled, 1-9999, e=Exit): " newratelimit
         if [ "$newratelimit" = "e" ]
         then
             echo -e "\n[Exiting]"; sleep 2
         elif echo "$newratelimit" | grep -qE "^(0|[1-9][0-9]{0,3})$" && \
             [ "$newratelimit" -ge 0 ] && [ "$newratelimit" -le 9999 ]
         then
             ratelimit="$newratelimit"
             echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: New Email Rate Limit entered (per hour): $ratelimit" >> $logfile
             saveconfig
         else
             previousValue="$ratelimit"
             ratelimit="${ratelimit:=0}"
             [ "$ratelimit" != "$previousValue" ] && \
             echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: New Email Rate Limit entered (per hour): $ratelimit" >> $logfile
             saveconfig
         fi
         ;;

      [Ee])
         saveconfig
         echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: AMTM Email notification configuration saved" >> $logfile
         timer=$timerloop
         break;;
    esac
done
}

# -------------------------------------------------------------------------------------------------------------------------

# AMTM Email Notification Functionality generously donated by @Martinski! Modified for TAILMON Purposes [Viktor Jaep]
# Creation Date: 2020-Jun-11 [Martinski W.], Last Modified: 2024-Feb-07 [Martinski W.]

# Checks that file $1 is the email library; loading anything else, such as a web page, could end this script
_ValidCEMLibrary_()
{
   [ -s "$1" ] && grep -q 'CEM_LIB_VERSION' "$1" && sh -n "$1" 2>/dev/null
}

# Installs or updates the shared email library ($1 = install or update)
_DownloadCEMLibraryFile_()
{
   local msgStr  retCode  cemtmp
   case "$1" in
        update) msgStr="Updating" ;;
       install) msgStr="Installing" ;;
             *) return 1 ;;
   esac

   printf "\33[2K\r"
   printf "${CGreen}\r[INFO: ${msgStr} the shared AMTM email library script file to support email notifications...]${CClear}"
   echo -e "$(date +'%b %d %Y %X') $(nvram get lan_hostname) TAILMON[$$] - INFO: ${msgStr} the shared AMTM email library script file to support email notifications..." >> $logfile

   mkdir -m 755 -p "$CUSTOM_EMAIL_LIBDir"
   # Download beside the library and check it, so a failed or wrong download never replaces a good copy
   cemtmp="${CUSTOM_EMAIL_LIBFile}.tmp.$$"
   curl -LSs --fail --retry 3 --retry-delay 5 --retry-connrefused \
   "${CEM_LIB_URL}/$CUSTOM_EMAIL_LIBName" -o "$cemtmp"
   curlCode="$?"

   if [ "$curlCode" -eq 0 ] && _ValidCEMLibrary_ "$cemtmp" && mv -f "$cemtmp" "$CUSTOM_EMAIL_LIBFile"
   then
       retCode=0
       chmod 755 "$CUSTOM_EMAIL_LIBFile"
       . "$CUSTOM_EMAIL_LIBFile"
       #printf "\nDone.\n"
   else
       retCode=1
       rm -f "$cemtmp"
       printf "\33[2K\r"
       printf "${CRed}\r[ERROR: Unable to download the shared library script file ($CUSTOM_EMAIL_LIBName).]${CClear}"
       echo -e "$(date +'%b %d %Y %X') $(nvram get lan_hostname) TAILMON[$$] - **ERROR**: Unable to download the shared AMTM email library script file [$CUSTOM_EMAIL_LIBName] (curl exit code $curlCode), or the file received was not valid. Any existing copy was kept." >> $logfile
   fi
   return "$retCode"
}

# $1 = FROM_NAME alias, $2 = subject, $3 = full path of the file with the body text, $4 = body title (optional)
_SendEMailNotification_()
{

   if [ -z "${amtmIsEMailConfigFileEnabled:+xSETx}" ]
   then
       printf "\33[2K\r"
       printf "${CRed}\r[ERROR: Email library script ($CUSTOM_EMAIL_LIBFile) *NOT* FOUND.]${CClear}"
       sleep 5
       echo -e "$(date +'%b %d %Y %X') $(nvram get lan_hostname) TAILMON[$$] - **ERROR**: Email library script [$CUSTOM_EMAIL_LIBFile] *NOT* FOUND." >> $logfile
       return 1
   fi

   if [ $# -lt 3 ] || [ -z "$1" ] || [ -z "$2" ] || [ -z "$3" ]
   then
       printf "\33[2K\r"
       printf "${CRed}\r[ERROR: INSUFFICIENT email parameters]${CClear}"
       sleep 5
       echo -e "$(date +'%b %d %Y %X') $(nvram get lan_hostname) TAILMON[$$] - **ERROR**: INSUFFICIENT email parameters." >> $logfile
       return 1
   fi
   local retCode  emailBodyTitleStr=""

   [ $# -gt 3 ] && [ -n "$4" ] && emailBodyTitleStr="$4"

   FROM_NAME="$1"
   _SendEMailNotification_CEM_ "$2" "-F=$3" "$emailBodyTitleStr"
   retCode="$?"

   if [ "$retCode" -eq 0 ]
   then
     printf "\33[2K\r"
     printf "${CGreen}\r[Email notification was sent successfully ($2)]${CClear}"
     echo -e "$(date +'%b %d %Y %X') $(nvram get lan_hostname) TAILMON[$$] - INFO: Email notification was sent successfully [$2]" >> $logfile
     sleep 5
   else
     printf "\33[2K\r"
     printf "${CRed}\r[ERROR: Failure to send email notification (Error Code: $retCode - $2).]${CClear}"
     echo -e "$(date +'%b %d %Y %X') $(nvram get lan_hostname) TAILMON[$$] - **ERROR**: Failure to send email notification [$2]" >> $logfile
     sleep 5
   fi

   return "$retCode"
}

# -------------------------------------------------------------------------------------------------------------------------
# sendmessage sends an AMTM email: $1 = 0 success/1 failure, $2 = event, $3 = old version (or the reason), $4 = new version (or the result), $5 = direction

sendmessage()
{

#If AMTM email functionality is disabled, return back to the function call
if [ "$amtmemailsuccess" == "0" ] && [ "$amtmemailfailure" == "0" ]; then
  return
fi

  #Load, install or update the shared AMTM Email integration library
  if _ValidCEMLibrary_ "$CUSTOM_EMAIL_LIBFile"
  then
    . "$CUSTOM_EMAIL_LIBFile"

    if [ -z "${CEM_LIB_VERSION:+xSETx}" ] || \
      _CheckLibraryUpdates_CEM_ "$CUSTOM_EMAIL_LIBDir" quiet
    then
      _DownloadCEMLibraryFile_ "update"
    fi
  else
      _DownloadCEMLibraryFile_ "install"
  fi

  cemIsFormatHTML=true
  cemIsVerboseMode=false
  tmpEMailBodyFile="/tmp/var/tmp/tmpEMailBody_${scriptFileNTag}.$$.TXT"

  ratelimiter
  emaillimit="$?"
  if [ "$emaillimit" -eq 0 ]
    then

    #Pick the scenario and send email
    if [ "$1" == "1" ] && [ "$amtmemailfailure" == "1" ]; then
      if [ "$2" == "Tailscale Service settings out-of-sync" ]; then
        emailSubject="ALERT: Tailscale Service settings out-of-sync"
        emailBodyTitle="ALERT: Tailscale Service settings out-of-sync"
        {
        printf "<b>Date/Time:</b> $(date +'%b %d %Y %X')\n"
        printf "\n"
        printf "<b>ALERT: TAILMON</b> is currently recovering from out-of-sync settings issues! TAILMON has detected\n"
        printf "that the Tailscale service settings are not in sync with the TAILMON config. This could be due to a\n"
        printf "Tailscale update. TAILMON has fixed the settings and restarted the Tailscale service/connection.\n"
        printf "\n"
        } > "$tmpEMailBodyFile"
      elif [ "$2" == "Tailscale Service Restarted" ]; then
        emailSubject="FAILURE: Tailscale Service Restarted"
        emailBodyTitle="FAILURE: Tailscale Service Restarted"
        {
        printf "<b>Date/Time:</b> $(date +'%b %d %Y %X')\n"
        printf "\n"
        printf "<b>FAILURE: TAILMON</b> has detected that the Tailscale service was dead and not connected. TAILMON\n"
        printf "has reset the service, and reestablished a connection to your Tailnet. Please investigate if this\n"
        printf "behavior continues to persist.\n"
        printf "\n"
        } > "$tmpEMailBodyFile"
      elif [ "$2" == "Router has been restarted" ]; then
        emailSubject="WARNING: Router Has Unexpectedly Restarted"
        emailBodyTitle="WARNING: Router Has Unexpectedly Restarted"
        {
        printf "<b>Date/Time:</b> $(date +'%b %d %Y %X')\n"
        printf "\n"
        printf "<b>WARNING: TAILMON</b> has detected that the router may have rebooted or was restarted. TAILMON\n"
        printf "has reset the service, and reestablished a connection to your Tailnet. Please investigate if this\n"
        printf "behavior continues to persist.\n"
        printf "\n"
        } > "$tmpEMailBodyFile"
      # Rung: added request email functionality
      elif [ "$2" == "Tailmon email requested" ]; then
        emailSubject="WARNING: Router Has Unexpectedly Restarted"
        emailBodyTitle="WARNING: Router Has Unexpectedly Restarted"
        {
        printf "<b>Date/Time:</b> $(date +'%b %d %Y %X')\n"
        printf "\n"
        printf "<b>WARNING: TAILMON</b> has been requested to send this email from the services-start script.\n"
        printf "If no additional email is received, this means that TAILMON has failed to start for some reason.\n"
        printf "Please investigate if this behavior continues to persist.\n"
        printf "\n"
        } > "$tmpEMailBodyFile"
      elif [ "$2" == "Unable to reach TAILMON repository" ]; then
        emailSubject="WARNING: Router unable to reach TAILMON Repository"
        emailBodyTitle="WARNING: Router unable to reach TAILMON Repository"
        {
        printf "<b>Date/Time:</b> $(date +'%b %d %Y %X')\n"
        printf "\n"
        printf "<b>WARNING: TAILMON</b> is unable to reach the TAILMON repository on GitHub in order to perform\n"
        printf "an autoupdate function. Please check your internet connectivity or any blocking tools in place.\n"
        printf "Please investigate if this behavior continues to persist.\n"
        printf "\n"
        } > "$tmpEMailBodyFile"
      elif [ "$2" == "TAILMON update refused" ]; then
        emailSubject="ALERT: TAILMON update was refused"
        emailBodyTitle="ALERT: TAILMON update was refused"
        {
        printf "<b>Date/Time:</b> $(date +'%b %d %Y %X')\n"
        printf "\n"
        printf "<b>ALERT: TAILMON</b> did not install an update, because it could not be confirmed as a genuine release.\n"
        printf "<b>Reason:</b> %s\n" "$3"
        printf "TAILMON v$version is still installed and running. Please only install TAILMON from $homeurl\n"
        printf "\n"
        } > "$tmpEMailBodyFile"
      elif [ "$2" == "TAILMON could not be authenticated" ]; then
        emailSubject="ALERT: TAILMON could not be authenticated"
        emailBodyTitle="ALERT: TAILMON could not be authenticated"
        {
        printf "<b>Date/Time:</b> $(date +'%b %d %Y %X')\n"
        printf "\n"
        printf "<b>ALERT: TAILMON</b> found that its own script failed the release signature check, and may have been altered.\n"
        printf "<b>Reason:</b> %s\n" "$3"
        printf "<b>Result:</b> %s\n" "$4"
        printf "If you did not change the script yourself, please check your router. Official source: $homeurl\n"
        printf "\n"
        } > "$tmpEMailBodyFile"
      elif [ "$2" == "Unable to reach Tailscale repository" ]; then
        emailSubject="WARNING: Router unable to reach Tailscale Repository"
        emailBodyTitle="WARNING: Router unable to reach Tailscale Repository"
        {
        printf "<b>Date/Time:</b> $(date +'%b %d %Y %X')\n"
        printf "\n"
        printf "<b>WARNING: TAILMON</b> is unable to reach the Tailscale repository in order to perform an\n"
        printf "autoupdate. Please check your internet connectivity or any blocking tools in place.\n"
        printf "Please investigate if this behavior continues to persist.\n"
        printf "\n"
        } > "$tmpEMailBodyFile"
      fi
      _SendEMailNotification_ "TAILMON v$version" "$emailSubject" "$tmpEMailBodyFile" "$emailBodyTitle"
    fi

    if [ "$1" == "0" ] && [ "$amtmemailsuccess" == "1" ]; then
      if [ "$2" == "Tailscale Successfully Updated" ]; then
        emailSubject="SUCCESS: Tailscale Binary was successfully updated via autoupdate"
        emailBodyTitle="SUCCESS: Tailscale Binary was successfully updated via autoupdate from v$3 to v$4"
        {
        printf "<b>Date/Time:</b> $(date +'%b %d %Y %X')\n"
        printf "\n"
        printf "<b>SUCCESS: TAILMON</b> has successfully autoupdated the Tailscale Binary to the latest version.\n"
        printf "\n"
        } > "$tmpEMailBodyFile"
      elif [ "$2" == "TAILMON Script Successfully Updated" ]; then
        if [ "$5" == "lt" ]; then
          emailSubject="SUCCESS: TAILMON was corrected to the configured track"
          emailBodyTitle="SUCCESS: TAILMON v$3 did not match the configured track and was corrected to v$4"
          {
          printf "<b>Date/Time:</b> $(date +'%b %d %Y %X')\n"
          printf "\n"
          printf "<b>SUCCESS: TAILMON</b> detected that the installed script (v$3) did not match the configured\n"
          printf "update track and has corrected it to the appropriate version (v$4) via autoupdate.\n"
          printf "\n"
          } > "$tmpEMailBodyFile"
        else
          emailSubject="SUCCESS: TAILMON was successfully updated via autoupdate"
          emailBodyTitle="SUCCESS: TAILMON was successfully updated via autoupdate from v$3 to v$4"
          {
          printf "<b>Date/Time:</b> $(date +'%b %d %Y %X')\n"
          printf "\n"
          printf "<b>SUCCESS: TAILMON</b> was successfully updated to the latest version via autoupdate.\n"
          printf "\n"
          } > "$tmpEMailBodyFile"
        fi
      fi
      _SendEMailNotification_ "TAILMON v$version" "$emailSubject" "$tmpEMailBodyFile" "$emailBodyTitle"
    fi

  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# Function to keep track of emails sent, and determine if they need to be rate-limited
ratelimiter()
{

#if rate limiting is disabled, exit right away
if [ "$ratelimit" = "0" ]; then
  return 0
fi

#Make sure log file exists
touch "$tmemails"

#check current time and 1h into the past
current_time=$(date +%s)
cutoff_time=$((current_time - 3600))

#create a temp file where current data will get moved over into that is less than 1hr old
tmemailstemp="${tmemails}.tmp"
awk -v cutoff="$cutoff_time" '$1 > cutoff' "$tmemails" > "$tmemailstemp"

#check to see how many emails have been sent in the last hour
recent_email_count=$(wc -l < "$tmemailstemp" | tr -d ' ')

printf "\33[2K\r"
printf "${CGreen}\r[Checking email rate limit... $recent_email_count/$ratelimit emails sent within the last hour]"
sleep 2

#logic to determine if rate limit has been hit
if [ "$recent_email_count" -ge "$ratelimit" ]
  then
    printf "\33[2K\r"
    printf "${CGreen}\r[Rate limit exceeded. Emails will be prevented from sending]"
    echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Email Rate limit exceeded ($ratelimit). Emails will be prevented from sending." >> $logfile
    sleep 2
    mv "$tmemailstemp" "$tmemails"
    return 1
  else
    printf "\33[2K\r"
    printf "${CGreen}\r[Rate within limits. Proceeding to send email]"
    sleep 1
    echo "$current_time" >> "$tmemailstemp"
    mv "$tmemailstemp" "$tmemails"
    return 0
fi

}

# -------------------------------------------------------------------------------------------------------------------------
# installdependencies checks for existence of entware, and if so proceed and install the packages, then run tailmon -config

installdependencies()
{
  clear
  if [ -f "/opt/bin/timeout" ] && [ -f "/opt/sbin/screen" ]; then
    vconfig
  else
    clear
    echo -e "${InvGreen} ${InvDkGray}${CWhite} Install Dependencies                                                                  ${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} Missing dependencies required by TAILMON will be installed during this process."
    echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
    echo ""
    echo -e "TAILMON has some dependencies in order to function correctly, namely, CoreUtils-Timeout"
    echo -e "and the Screen utility. These utilities require you to have Entware already installed"
    echo -e "using the AMTM tool. If Entware is present, the Timeout and Screen utilities will"
    echo -e "automatically be downloaded and installed during this process."
    echo ""
    echo -e "${CGreen}CoreUtils-Timeout${CClear} is a utility that provides more stability for certain routers (like"
    echo -e "the RT-AC86U) which has a tendency to randomly hang scripts running on this router model."
    echo ""
    echo -e "${CGreen}Screen${CClear} is a utility that allows you to run SSH scripts in a standalone environment"
    echo -e "directly on the router itself, instead of running your commands or a script from a network-"
    echo -e "attached SSH client. This can provide greater stability due to it running on the router"
    echo -e "itself."
    echo ""
    [ -z "$($timeoutcmd$timeoutsec nvram get odmpid)" ] && RouterModel="$($timeoutcmd$timeoutsec nvram get productid)" || RouterModel="$($timeoutcmd$timeoutsec nvram get odmpid)" # Thanks @thelonelycoder for this logic
    echo -e "Your router model is: ${CGreen}$RouterModel${CClear}"
    echo ""
    echo -e "Ready to install?"
    if promptyn "[y/n]: "
      then
        if [ -d "/opt" ]; then # Does entware exist? If yes proceed, if no error out.
          echo ""
          echo -e "\n${CClear}Updating Entware Packages..."
          echo ""
          opkg update
          echo ""
          echo -e "Installing Entware ${CGreen}CoreUtils-Timeout${CClear} Package...${CClear}"
          echo ""
          opkg install coreutils-timeout
          echo ""
          echo -e "Installing Entware ${CGreen}Screen${CClear} Package...${CClear}"
          echo ""
          opkg install screen
          echo ""
          echo -e "Install completed..."
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Entware dependencies installed." >> $logfile
          echo ""
          read -rsp $'Press any key to continue...\n' -n1 key
          echo ""
          echo -e "Executing Configuration Utility..."
          sleep 1
          vconfig
        else
          clear
          echo -e "${CRed}ERROR: Entware was not found on this router...${CClear}"
          echo -e "Please install Entware using the AMTM utility before proceeding..."
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Entware was not found installed on router. Please investigate." >> $logfile
          echo ""
          read -rsp $'Press any key to continue...\n' -n1 key
          exit 1
        fi
    else
      echo ""
      echo -e "\n${CClear}[Exiting]"
      echo ""
      sleep 1
      exit 0
    fi
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# reinstalldependencies force re-installs the entware packages

reinstalldependencies()
{
  clear
  echo -e "${InvGreen} ${InvDkGray}${CWhite} Re-install Dependencies                                                               ${CClear}"
  echo -e "${InvGreen} ${CClear}"
  echo -e "${InvGreen} ${CClear} Missing dependencies required by TAILMON will be re-installed during this process."
  echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
  echo ""
  echo -e "Would you like to re-install the CoreUtils-Timeout and the Screen utility? These"
  echo -e "utilities require you to have Entware already installed using the AMTM tool. If Entware"
  echo -e "is present, the Timeout and Screen utilities will be uninstalled, downloaded and re-"
  echo -e "installed during this setup process..."
  echo ""
  echo -e "${CGreen}CoreUtils-Timeout${CClear} is a utility that provides more stability for certain routers (like"
  echo -e "the RT-AC86U) which has a tendency to randomly hang scripts running on this router"
  echo -e "model."
  echo ""
  echo -e "${CGreen}Screen${CClear} is a utility that allows you to run SSH scripts in a standalone environment"
  echo -e "directly on the router itself, instead of running your commands or a script from a"
  echo -e "network-attached SSH client. This can provide greater stability due to it running on"
  echo -e "the router itself."
  echo ""
  [ -z "$($timeoutcmd$timeoutsec nvram get odmpid)" ] && RouterModel="$($timeoutcmd$timeoutsec nvram get productid)" || RouterModel="$($timeoutcmd$timeoutsec nvram get odmpid)" # Thanks @thelonelycoder for this logic
  echo -e "Your router model is: ${CGreen}$RouterModel${CClear}"
  echo ""
  echo -e "Force Re-install?"
  if promptyn "[y/n]: "
    then
      if [ -d "/opt" ]; then # Does entware exist? If yes proceed, if no error out.
        echo ""
        echo -e "\nUpdating Entware Packages..."
        echo ""
        opkg update
        echo ""
        echo -e "Force Re-installing Entware ${CGreen}CoreUtils-Timeout${CClear} Package..."
        echo ""
        opkg install --force-reinstall coreutils-timeout
        echo ""
        echo -e "Force Re-installing Entware ${CGreen}Screen${CClear} Package..."
        echo ""
        opkg install --force-reinstall screen
        echo ""
        echo -e "Re-install completed..."
        echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Entware dependencies re-installed." >> $logfile
        echo ""
        read -rsp $'Press any key to continue...\n' -n1 key
      else
        clear
        echo -e "${CRed}ERROR: Entware was not found on this router...${CClear}"
        echo -e "Please install Entware using the AMTM utility before proceeding..."
        echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Entware was not found installed on router. Please investigate." >> $logfile
        echo ""
        read -rsp $'Press any key to continue...\n' -n1 key
        exit 1
      fi
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# vsetup provide a menu interface to allow for initial component installs, uninstall, etc.

vsetup()
{
  if [ ! -f "/opt/bin/timeout" ] || [ ! -f "/opt/sbin/screen" ]; then
    installdependencies
  fi

  # Grab the TAILMON config file and read it in
  if [ -f $config ]; then
    source $config
  else
    initialsetup
  fi

  while true; do

    clear # Initial Setup
    if [ -f $config ]; then
      source $config
    else
      saveconfig
    fi

    if tailscaleready; then tsinstalleddisp="Installed"; else tsinstalleddisp="Not Installed"; fi
    if [ $exitnode -eq 0 ]; then exitnodedisp="No"; elif [ $exitnode -eq 1 ]; then exitnodedisp="Yes"; fi
    if [ $advroutes -eq 0 ]; then advroutesdisp="No"; elif [ $advroutes -eq 1 ]; then advroutesdisp="Yes ($routes)"; fi
    if [ $accroutes -eq 0 ]; then accroutesdisp="No"; elif [ $accroutes -eq 1 ]; then accroutesdisp="Yes"; fi
    if [ $sshenable -eq 0 ]; then sshenabledisp="No"; elif [ $sshenable -eq 1 ]; then sshenabledisp="Yes"; fi
    tsver=$(tailscale version | awk 'NR==1 {print $1}') >/dev/null 2>&1
    if [ -z "$tsver" ]; then tsver="0.00"; fi
    selfsigcheck
    # Opened from the monitoring screen, the restart waits until this menu is closed
    if [ "$selfsigrestart" -eq 1 ] && [ "$inmonitor" -eq 0 ]; then
      sleep 2
      exec sh /jffs/scripts/tailmon.sh -setup
    fi

    echo -e "${InvGreen} ${InvDkGray}${CWhite} TAILMON Main Setup and Configuration Menu                                             ${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} Please choose from the various options below, which allow you to perform high level${CClear}"
    echo -e "${InvGreen} ${CClear} actions in the management of the TAILMON script.${CClear}"
    echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
    echo -e "${InvGreen} ${CClear}"
    selfsigblock
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 1)${CClear} : Install Tailscale Entware Package(s)         : ${CGreen}$tsinstalleddisp${CClear}"

    printf "\33[2K\r"
    printf "${CGreen}\r[Checking Services...Stand By]"

    /opt/etc/init.d/S06tailscaled check >/dev/null 2>&1
    tsservice=$?
    if [ $tsservice -ne 0 ]; then tsservicedisp="Stopped"; else tsservicedisp="Started"; fi

    tailscale status >/dev/null 2>&1
    tsconn=$?
    if [ $tsconn -ne 0 ]; then tsconndisp="Disconnected"; else tsconndisp="Connected"; fi

    printf "\33[2K\r"

    if [ "$tsinstalleddisp" == "Installed" ]; then
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}  |-${CClear}-- ${CGreen}(R)${CClear}e-${CGreen}(S)${CClear}tart / S${CGreen}(T)${CClear}op Tailscale Service${CClear}      |--- ${CGreen}$tsservicedisp${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}  |-${CClear}-- ${CGreen}(U)${CClear}p / ${CGreen}(D)${CClear}own Tailscale Connection${CClear}           |--- ${CGreen}$tsconndisp${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}  |-${CClear}-- U${CGreen}(P)${CClear}date Tailscale Binary to latest version  |--- ${CGreen}v$tsver${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}  |-${CClear}-- Update Tailscale Binary to latest ${CGreen}(B)${CRed}ETA${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}  |-${CClear}-- ${CGreen}(F)${CClear}orce Downgrade to Older Tailscale version${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}  |-${CClear}-- ${CGreen}(I)${CClear}ssue Connection '--reset' Command${CClear}"
    fi

    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 2)${CClear} : Uninstall Tailscale Entware Package(s)${CClear}"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 3)${CClear} : Set Tailscale Operating Mode                 : ${CGreen}$tsoperatingmode${CClear}"
    if [ "$tsoperatingmode" == "Custom" ]; then
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}  |-${CClear}-- Edit Custom ${InvGreen}${CWhite}(O)${CClear}peration Mode Settings${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 4)${CClear}${CDkGray} : Configure this Router as Exit Node           : $exitnodedisp${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 5)${CClear}${CDkGray} : Advertise Routes on this router              : $advroutesdisp${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 6)${CClear}${CDkGray} : Enable Site-to-Site functionality on router  : $accroutesdisp${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 7)${CClear}${CDkGray} : Enable Tailscale SSH server                  : $sshenabledisp${CClear}"
    else
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 4)${CClear} : Configure this Router as Exit Node           : ${CGreen}$exitnodedisp${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 5)${CClear} : Advertise Routes on this router              : ${CGreen}$advroutesdisp${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 6)${CClear} : Enable Site-to-Site functionality on router  : ${CGreen}$accroutesdisp${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 7)${CClear} : Enable Tailscale SSH server                  : ${CGreen}$sshenabledisp${CClear}"
    fi
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 8)${CClear} : Custom configuration options for TAILMON${CClear}"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( 9)${CClear} : Force reinstall Entware dependencies${CClear}"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(10)${CClear} : Check for latest updates${CClear}"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(11)${CClear} : Uninstall TAILMON${CClear}"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}  | ${CClear}"
    if tailscaleready; then
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( L)${CClear} : Launch TAILMON in Monitoring Mode (${CGreen}sh /jffs/scripts/tailmon.sh${CClear})"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( M)${CClear} : Launch TAILMON in Monitoring Mode using SCREEN (${CGreen}sh /jf..ts/tailmon.sh -screen${CClear})"
    else
      echo -e "${InvGreen} ${CClear} ${InvDkGray}( L) : Launch TAILMON in Monitoring Mode              : Unavailable (install Tailscale first)${CClear}"
      echo -e "${InvGreen} ${CClear} ${InvDkGray}( M) : Launch TAILMON using SCREEN                   : Unavailable (install Tailscale first)${CClear}"
    fi
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}  | ${CClear}"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}( e)${CClear} : Exit${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
    echo ""
    if [ "$tsinstalleddisp" == "Installed" ]; then
      if [ "$tsoperatingmode" == "Custom" ]; then
        read -p "Please select? (1-11, R/S/T/U/D/P/B/F/I/O/L/M, e=Exit): " SelectSlot
      else
        read -p "Please select? (1-11, R/S/T/U/D/P/B/F/I/L/M, e=Exit): " SelectSlot
      fi
    else
      read -p "Please select? (1-11, e=Exit): " SelectSlot
    fi
      case $SelectSlot in

        [Rr]) echo ""; restarttsc;;

        [Ss]) echo ""; startts;;

        [Tt]) echo ""; stopts;;

        [Uu]) echo ""; tsup;;

        [Dd]) echo ""; tsdown;;

        [Ll])
          if tailscaleready; then
            exec sh /jffs/scripts/tailmon.sh -noswitch
          else
            monitoringblocked pause
          fi
          ;;

        [Mm])
          if tailscaleready; then
            exec sh /jffs/scripts/tailmon.sh -screen -now
          else
            monitoringblocked pause
          fi
          ;;

        [Oo]) if [ "$tsoperatingmode" == "Custom" ]; then
                customconfig
              fi ;;

        [Pp]) echo ""; tsupdate;;

        [Bb]) echo ""; tsbeta;;

        [Ff]) echo ""; tsdowngrade;;

        [Ii]) echo ""; tsreset;;

        1) installts;;

        2) uninstallts;;

        3) operatingmode;;

        4) if [ "$tsoperatingmode" != "Custom" ]; then
             exitnodets
           fi ;;

        5) if [ "$tsoperatingmode" != "Custom" ]; then
             advroutests
           fi ;;

        6) if [ "$tsoperatingmode" != "Custom" ]; then
             accroutests
           fi ;;

        7) if [ "$tsoperatingmode" != "Custom" ]; then
             sshts
           fi ;;

        8) installdependencies;;

        9) reinstalldependencies;;

        10) vupdate;;

        11) vuninstall;;

        [Ee]) echo -e "${CClear}"; timer=$timerloop; break;;

      esac
  done
}

# -------------------------------------------------------------------------------------------------------------------------
# vconfig is a function that provides a UI to choose various options for tailmon

vconfig()
{
  # Grab the TAILMON config file and read it in
  if [ -f $config ]; then
    source $config
  else
    initialsetup
  fi

  while true; do

    if [ $keepalive -eq 0 ]; then
      keepalivedisp="No"
    else
      keepalivedisp="Yes"
    fi

    if [ $persistentsettings -eq 0 ]; then
      persistentsettingsdisp="No"
    else
      persistentsettingsdisp="Yes"
    fi

    if [ "$amtmemailsuccess" == "0" ] && [ "$amtmemailfailure" == "0" ]; then
      amtmemailsuccfaildisp="Disabled"
    elif [ "$amtmemailsuccess" == "1" ] && [ "$amtmemailfailure" == "0" ]; then
      amtmemailsuccfaildisp="Success"
    elif [ "$amtmemailsuccess" == "0" ] && [ "$amtmemailfailure" == "1" ]; then
      amtmemailsuccfaildisp="Failure"
    elif [ "$amtmemailsuccess" == "1" ] && [ "$amtmemailfailure" == "1" ]; then
      amtmemailsuccfaildisp="Success, Failure"
    else
      amtmemailsuccfaildisp="Disabled"
    fi

    rldisp=""
    if [ "$amtmemailsuccess" = "1" ] || [ "$amtmemailfailure" = "1" ]
      then
        if [ "$ratelimit" = "0" ]; then
          rldisp="| ${CRed}RL"
        else
          rldisp="| ${CGreen}RL:$ratelimit/h"
        fi
    fi

    # Earlier versions could save the letter e here, so go by what is in post-mount
    case "$autostart" in
      0|1) ;;
      *) if grep -q -F "tailmon.sh -screen" /jffs/scripts/post-mount 2>/dev/null; then autostart=1; else autostart=0; fi ;;
    esac
    if [ $autostart -eq 0 ]; then
      autostartdisp="Disabled"
    elif [ $autostart -eq 1 ]; then
      autostartdisp="Enabled"
    fi

    #scheduler colors and indicators
    if [ "$schedule" = "0" ]
    then
       schedtime="${CDkGray}01:00${CClear}"
    elif [ "$schedule" = "1" ]
    then
       schedhrs="$(printf "%02d" "$schedulehrs")"
       schedmin="$(printf "%02d" "$schedulemin")"
       schedtime="${CGreen}$schedhrs:$schedmin${CClear}"
    fi

    clear
    echo -e "${InvGreen} ${InvDkGray}${CWhite} TAILMON Configuration Option                                                          ${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} Please choose from the various options below, which allow you to modify certain${CClear}"
    echo -e "${InvGreen} ${CClear} customizable parameters that affect the operation of this script.${CClear}"
    echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(1)${CClear} : Keep Tailscale Service Alive                 : ${CGreen}$keepalivedisp"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(2)${CClear} : Timer Check Loop Interval                    : ${CGreen}${timerloop}sec"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(3)${CClear} : Custom Event Log size (rows)                 : ${CGreen}$logsize"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(4)${CClear} : AMTM Email Notifications / Rate Limiting     : ${CGreen}$amtmemailsuccfaildisp $rldisp"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(5)${CClear} : Keep settings on Tailscale Entware updates   : ${CGreen}$persistentsettingsdisp"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(6)${CClear} : Autostart TAILMON on Reboot                  : ${CGreen}$autostartdisp"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(7)${CClear} : Schedule TAILMON + Tailscale Autoupdate      : ${CGreen}$schedtime${CClear}"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite} | ${CClear}"
    echo -e "${InvGreen} ${CClear} ${InvDkGray}${CWhite}(e)${CClear} : Exit${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
    echo ""
    read -p "Please select? (1-7, e=Exit): " SelectSlot
      case $SelectSlot in
        1)
          clear
          echo -e "${InvGreen} ${InvDkGray}${CWhite} Keep Tailscale Service Alive                                                          ${CClear}"
          echo -e "${InvGreen} ${CClear}"
          echo -e "${InvGreen} ${CClear} Please indicate if you want TAILMON to check the status of the Tailscale Service${CClear}"
          echo -e "${InvGreen} ${CClear} and restart it if necessary? While Tailscale overall is fairly stable, there are${CClear}"
          echo -e "${InvGreen} ${CClear} instances where the service will terminate."
          echo -e "${InvGreen} ${CClear}"
          echo -e "${InvGreen} ${CClear} (Default = No)${CClear}"
          echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
          echo ""
          echo -e "${CClear}Current: ${CGreen}$keepalivedisp${CClear}"
          echo ""
          echo -e "Keep Alive?"
          if promptyn "[y/n]: "
            then
              keepalive=1
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON keepalive enabled." >> $logfile
            else
              keepalive=0
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON keepalive disabled." >> $logfile
          fi
          saveconfig
        ;;

        2) timerloopconfig
        ;;

        3)
          clear
          echo -e "${InvGreen} ${InvDkGray}${CWhite} Custom Event Log Size                                                                 ${CClear}"
          echo -e "${InvGreen} ${CClear}"
          echo -e "${InvGreen} ${CClear} Please indicate below how large you would like your Event Log to grow. I'm a poet${CClear}"
          echo -e "${InvGreen} ${CClear} and didn't even know it. By default, with 2000 rows, you will have many months of${CClear}"
          echo -e "${InvGreen} ${CClear} Event Log data."
          echo -e "${InvGreen} ${CClear}"
          echo -e "${InvGreen} ${CClear} Use 0 to Disable, max number of rows is 9999. (Default = 2000)"
          echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
          echo ""
          echo -e "${CClear}Current: ${CGreen}$logsize${CClear}"
          echo ""
          read -p "Please enter Log Size (in rows)? (0-9999, e=Exit): " NEWLOGSIZE

            if [ "$NEWLOGSIZE" == "e" ]; then
              echo -e "\n[Exiting]"; sleep 1
            elif [ $NEWLOGSIZE -ge 0 ] && [ $NEWLOGSIZE -le 9999 ]; then
              logsize=$NEWLOGSIZE
              saveconfig
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Event log size configured for $logsize rows." >> $logfile
            else
              logsize=2000
              saveconfig
            fi
        ;;

        4)
          amtmevents
          source $config
        ;;

        5)
          clear
          echo -e "${InvGreen} ${InvDkGray}${CWhite} Keep Settings Persistent on Tailscale Entware Updates                                 ${CClear}"
          echo -e "${InvGreen} ${CClear}"
          echo -e "${InvGreen} ${CClear} Please indicate if you want TAILMON to check the Tailscale Service settings on${CClear}"
          echo -e "${InvGreen} ${CClear} a regular basis to determine if settings are out-of-sync due to a possible${CClear}"
          echo -e "${InvGreen} ${CClear} Tailscale Entware upgrade? A common side-effect after updating the Tailscale${CClear}"
          echo -e "${InvGreen} ${CClear} Entware package is that it will remove your previously configured settings,${CClear}"
          echo -e "${InvGreen} ${CClear} which could cause your router to no longer participate on your tailnet.${CClear}"
          echo -e "${InvGreen} ${CClear}"
          echo -e "${InvGreen} ${CClear} (Default = No)${CClear}"
          echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
          echo ""
          echo -e "${CClear}Current: ${CGreen}$persistentsettingsdisp${CClear}"
          echo ""
          echo -e "Keep Settings Persistent?"
          if promptyn "[y/n]: "
            then
              persistentsettings=1
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON Keep Settings Persistent enabled." >> $logfile
            else
              persistentsettings=0
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON Keep Settings Persistent disabled." >> $logfile
          fi
          saveconfig
        ;;

        6) autostart;;

        7) scheduleautoupdates;;

        [Ee]) echo -e "${CClear}\n[Exiting]"; sleep 1; resettimer=1; break ;;

      esac
  done
}

# -------------------------------------------------------------------------------------------------------------------------
# restarttailmon restarts into an updated TAILMON on its main screen, using a SCREEN session if Setup was opened on its own

restarttailmon()
{
  if [ "$inmonitor" -eq 1 ] || [ -n "$STY" ]; then
    exec sh /jffs/scripts/tailmon.sh -noswitch
  fi

  # A monitor that still runs the old version in its SCREEN session is told to restart as well
  if /opt/sbin/screen -ls 2>/dev/null | grep -q "tailmon"; then
    echo > /jffs/addons/tailmon.d/updated.txt
  fi
  exec sh /jffs/scripts/tailmon.sh -screen -now
}

# -------------------------------------------------------------------------------------------------------------------------
# startedbyupdate is true when an older version installed this one and then started it in its own place: the process is older than the script

startedbyupdate()
{
  local statline upsecs uprest filetime
  { read -r statline < /proc/self/stat; read -r upsecs uprest < /proc/uptime; } 2>/dev/null
  filetime="$(date -r "$apppath" +%s 2>/dev/null)"
  set -- $statline
  case "${upsecs%%.*}/${22}/$filetime" in
    *[!0-9/]*|/*|*//*|*/) return 1 ;;
  esac
  [ $((${upsecs%%.*} - ${22} / 100)) -gt $(($(date +%s) - filetime)) ]
}

# -------------------------------------------------------------------------------------------------------------------------
# vupdate is a function that provides a UI to check for script updates and allows you to install the latest version...

vupdate()
{

  while true; do

    updatecheck # Check for the latest stable version from source repository
    betacheck # Check for the latest beta version from source repository

    if [ "$track" = "0" ]; then
      trackdisp="Stable"
    else
      trackdisp="Beta"
    fi

    clear
    echo -e "${InvGreen} ${InvDkGray}${CWhite} Update Utility                                                                        ${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} This utility allows you to check, download and install updates from your preferred"
    echo -e "${InvGreen} ${CClear} Beta/Stable track subscription."
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} (Default = 0 - Stable)"
    echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear}${CWhite} Stable Track${CClear}"
    echo -e "${InvGreen} ${CClear} Local Version:       ${CGreen}$version${CClear}"
    echo -e "${InvGreen} ${CClear} Official Version:    ${CGreen}$DLversion${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear}${CWhite} Beta Track"
    echo -e "${InvGreen} ${CClear} Local Version:       ${CGreen}$version${CClear}"
    echo -e "${InvGreen} ${CClear} Latest Beta Version: ${CGreen}$Bversion${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} Your subscribed track: ${CGreen}$trackdisp${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo ""

    if [ "$track" = "0" ]; then
      if [ "$version" == "$DLversion" ]
      then
        echo -e "You are on the latest ${CGreen}STABLE${CClear} version! Download & Overwrite, or change Tracks?${CClear}"
        read -p "(Stable = 0, Beta = 1, Download = y/n, e=Exit): " SelectUpdate
        case $SelectUpdate in
          0)
            track=0
            saveconfig
            ;;

          1)
            track=1
            saveconfig
            ;;

          [Yy])
            echo ""
            echo -e "\nDownloading TAILMON ${CGreen}STABLE${CClear}"
            if downloadtailmon main "$DLversion"; then
              echo ""
              echo -e "Signature: ${CGreen}verified${CClear} (key $(printf '%.16s' "$relsigfp")..., signed ${relsigsigned:-at an unknown time})"
              echo -e "Download successful!${CClear}"
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON update successfully downloaded and installed." >> $logfile
              echo ""
              read -rsp $'Press any key to restart TAILMON...\n' -n1 key
              restarttailmon
            else
              echo ""
              echo -e "${CRed}$dlerr Your current version has not been changed.${CClear}"
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: TAILMON update was not installed. $dlerr Current version was left unchanged." >> $logfile
              echo ""
              read -rsp $'Press any key to continue...\n' -n1 key
            fi
            ;;

          [Nn])
            echo ""
            echo ""
            echo -e "${CClear}Exiting Update Utility..."
            sleep 1
            return
            ;;

          [Ee])
            echo ""
            echo ""
            echo -e "${CClear}Exiting Update Utility..."
            sleep 1
            return
            ;;
        esac

      else

        echo -e "New ${CGreen}STABLE${CClear} version available! Download & Upgrade, or change Tracks?${CClear}"
        read -p "(Stable = 0, Beta = 1, Download = y/n, e=Exit): " SelectUpdate
        case $SelectUpdate in
          0)
            track=0
            saveconfig
            ;;

          1)
            track=1
            saveconfig
            ;;

          [Yy])
            echo ""
            echo -e "\nDownloading TAILMON ${CGreen}STABLE${CClear}"
            if downloadtailmon main "$DLversion"; then
              echo ""
              echo -e "Signature: ${CGreen}verified${CClear} (key $(printf '%.16s' "$relsigfp")..., signed ${relsigsigned:-at an unknown time})"
              echo -e "Download successful!${CClear}"
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON update successfully downloaded and installed." >> $logfile
              echo ""
              read -rsp $'Press any key to restart TAILMON...\n' -n1 key
              restarttailmon
            else
              echo ""
              echo -e "${CRed}$dlerr Your current version has not been changed.${CClear}"
              echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: TAILMON update was not installed. $dlerr Current version was left unchanged." >> $logfile
              echo ""
              read -rsp $'Press any key to continue...\n' -n1 key
            fi
            ;;

          [Nn])
            echo ""
            echo ""
            echo -e "${CClear}Exiting Update Utility..."
            sleep 1
            return
            ;;

          [Ee])
            echo ""
            echo ""
            echo -e "${CClear}Exiting Update Utility..."
            sleep 1
            return
            ;;
        esac

      fi

    elif [ "$track" = "1" ]; then

        if [ "$version" == "$Bversion" ]; then
          echo -e "You are on the latest ${CGreen}BETA${CClear} version! Download & Overwrite, or change Tracks?${CClear}"
          read -p "(Stable = 0, Beta = 1, Download = y/n, e=Exit): " SelectUpdate
          case $SelectUpdate in
            0)
              track=0
              saveconfig
              ;;

            1)
              track=1
              saveconfig
              ;;

            [Yy])
              echo ""
              echo -e "\nDownloading TAILMON ${CGreen}BETA${CClear}"
              if downloadtailmon develop "$Bversion"; then
                echo ""
                echo -e "Signature: ${CGreen}verified${CClear} (key $(printf '%.16s' "$relsigfp")..., signed ${relsigsigned:-at an unknown time})"
                echo -e "Download successful!${CClear}"
                echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON BETA update successfully downloaded and installed." >> $logfile
                echo ""
                read -rsp $'Press any key to restart TAILMON...\n' -n1 key
                restarttailmon
              else
                echo ""
                echo -e "${CRed}$dlerr Your current version has not been changed.${CClear}"
                echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: TAILMON BETA update was not installed. $dlerr Current version was left unchanged." >> $logfile
                echo ""
                read -rsp $'Press any key to continue...\n' -n1 key
              fi
              ;;

            [Nn])
              echo ""
              echo ""
              echo -e "${CClear}Exiting Update Utility..."
              sleep 1
              return
              ;;

            [Ee])
              echo ""
              echo ""
              echo -e "${CClear}Exiting Update Utility..."
              sleep 1
              return
              ;;
          esac


        else

          echo -e "New ${CGreen}BETA${CClear} version available! Download & Upgrade, or change Tracks?${CClear}"
          read -p "(Stable = 0, Beta = 1, Download = y/n, e=Exit): " SelectUpdate
          case $SelectUpdate in
            0)
              track=0
              saveconfig
              ;;

            1)
              track=1
              saveconfig
              ;;

            [Yy])
              echo ""
              echo -e "\nDownloading TAILMON ${CGreen}BETA${CClear}"
              if downloadtailmon develop "$Bversion"; then
                echo ""
                echo -e "Signature: ${CGreen}verified${CClear} (key $(printf '%.16s' "$relsigfp")..., signed ${relsigsigned:-at an unknown time})"
                echo -e "Download successful!${CClear}"
                echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON BETA update successfully downloaded and installed." >> $logfile
                echo ""
                read -rsp $'Press any key to restart TAILMON...\n' -n1 key
                restarttailmon
              else
                echo ""
                echo -e "${CRed}$dlerr Your current version has not been changed.${CClear}"
                echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: TAILMON BETA update was not installed. $dlerr Current version was left unchanged." >> $logfile
                echo ""
                read -rsp $'Press any key to continue...\n' -n1 key
              fi
              ;;

            [Nn])
              echo ""
              echo ""
              echo -e "${CClear}Exiting Update Utility..."
              sleep 1
              return
              ;;

            [Ee])
              echo ""
              echo ""
              echo -e "${CClear}Exiting Update Utility..."
              sleep 1
              return
              ;;
          esac
        fi
    fi
  done
}

# -------------------------------------------------------------------------------------------------------------------------
# updatecheck is a function that downloads the latest update version file, and compares it with what's currently installed

updatecheck()
{

  UpdateNotify=0

  # Download the latest version file from the source repository
  curl --silent --retry 3 --connect-timeout 3 --max-time 6 --retry-delay 1 --retry-all-errors --fail "https://raw.githubusercontent.com/ViktorJp/TAILMON/main/version.txt" -o "/jffs/addons/tailmon.d/version.txt"

  if [ -f $dlverpath ]
    then
      # Read in its contents for the current version file
      DLversion=$(cat $dlverpath)

      # Compare the new version with the old version and log it
      if [ "$beta" == "1" ]; then   # Check if Dev/Beta Mode is enabled and disable notification message
        UpdateNotify=0
      elif [ -n "$DLversion" ] && [ "$DLversion" != "$version" ]; then
        DLversionPF=$(printf "%-8s" $DLversion)
        versionPF=$(printf "%-8s" $version)
        UpdateNotify="${InvYellow} ${InvDkGray}${CWhite} Stable Track Update available: v$versionPF -> v$DLversionPF                                                        ${CClear}"
      else
        UpdateNotify=0
      fi
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# betacheck is a function that downloads the latest beta version file, and compares it with what's currently installed

betacheck()
{

  BUpdateNotify=0

  # Download the latest version file from the source repository
  curl --silent --retry 3 --connect-timeout 3 --max-time 6 --retry-delay 1 --retry-all-errors --fail "https://raw.githubusercontent.com/ViktorJp/TAILMON/develop/version.txt" -o "/jffs/addons/tailmon.d/beta.txt"

  if [ -f $bverpath ]
    then
      # Read in its contents for the current version file
      Bversion=$(cat $bverpath)

      # Compare the new version with the old version and log it
      if [ "$beta" == "1" ]; then   # Check if Dev/Beta Mode is enabled and disable notification message
        BUpdateNotify=0
      elif [ -n "$Bversion" ] && [ "$Bversion" != "$version" ]; then
        BversionPF=$(printf "%-8s" $Bversion)
        versionPF=$(printf "%-8s" $version)
        BUpdateNotify="${InvYellow} ${InvDkGray}${CWhite} Beta Track Update available: v$versionPF -> v$BversionPF                                                          ${CClear}"
      else
        BUpdateNotify=0
      fi

  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# vuninstall is a function that uninstalls and removes all traces of tailmon/tailscale from your router...

vuninstall()
{
  while true; do
    clear
    echo -e "${InvGreen} ${InvDkGray}${CWhite} Uninstall Utility                                                                     ${CClear}"
    echo -e "${InvGreen} ${CClear}"
    echo -e "${InvGreen} ${CClear} You are about to uninstall TAILMON and optionally, Tailscale from your router! This"
    echo -e "${InvGreen} ${CClear} action is irreversible."
    echo -e "${InvGreen} ${CClear}${CDkGray}---------------------------------------------------------------------------------------${CClear}"
    echo ""
    echo -e "Do you wish to proceed?${CClear}"
    if promptyn "[y/n]: "; then
      echo ""
      echo -e "\nAre you sure? Please type 'y' to validate you wish to proceed.${CClear}"
        if promptyn "[y/n]: "; then
          #Remove and uninstall files/directories
          rm -f -r /jffs/addons/tailmon.d >/dev/null 2>&1
          rm -f /jffs/scripts/tailmon.sh >/dev/null 2>&1
          sed -i -e '/tailmon.sh/d' /jffs/scripts/post-mount >/dev/null 2>&1
          sed -i -e '/tailmon.sh/d' /jffs/scripts/services-start >/dev/null 2>&1
          sed -i -e '/^alias tailmon=/d' /jffs/configs/profile.add >/dev/null 2>&1
          cru d RunTAILMONcheck >/dev/null 2>&1
          echo ""
          echo -e "\n${CGreen}TAILMON has been uninstalled...${CClear}"
          echo ""
          if [ -f "/opt/bin/tailscale" ]; then
            echo -e "Would you also like to uninstall Tailscale from your router?"
            if promptyn "[y/n]: "; then
              if [ -d "/opt" ]; then # Does entware exist? If yes proceed, if no error out.
                echo ""
                echo -e "\n${CGreen}Shutting down Tailscale...${CClear}"
                tailscale logout
                tailscale down
                /opt/etc/init.d/S06tailscaled stop
                echo ""
                echo -e "\n${CGreen}Removing firewall-start entries...${CClear}"
                #remove firewall-start entry if found
                if [ -f /jffs/scripts/firewall-start ]; then
                  if grep -q -F "if [ -x /opt/bin/tailscale ]; then tailscale down; tailscale up; fi" /jffs/scripts/firewall-start; then
                    sed -i -e '/tailscale down/d' /jffs/scripts/firewall-start
                  fi
                fi
                echo -e "\n${CGreen}Updating Entware Packages...${CClear}"
                echo ""
                opkg update
                echo ""
                echo -e "${CGreen}Uninstalling Entware Tailscale Package(s)...${CClear}"
                echo ""

                archker=$(opkg print-architecture | grep "armv7-2.6")
                if [ -z "$archker" ]; then
                  opkg remove tailscale
                else
                  opkg remove tailscale_nohf #remove special tailscale package for arm7 kernel 2.6
                fi
                rm -f /opt/var/tailscaled.state >/dev/null 2>&1
                rm -r /opt/var/lib/tailscale >/dev/null 2>&1
                rm -r /opt/var/run/tailscale >/dev/null 2>&1
                rm -r /var/run/tailscale >/dev/null 2>&1
                rm -r /var/lib/tailscale >/dev/null 2>&1

                echo ""
                read -rsp $'Press any key to continue...\n' -n1 key
                echo ""
                echo -e "${CClear}"
                exit 0
                break
              else
                clear
                echo -e "${CRed}ERROR: Entware was not found on this router...${CClear}"
                echo -e "Please install Entware using the AMTM utility before proceeding..."
                echo ""
                read -rsp $'Press any key to continue...\n' -n1 key
                exit 1
              fi
              exit 0
            else
              echo ""
              echo -e "\nExiting Uninstall Utility...${CClear}"
              sleep 1
              echo ""
              echo -e "${CClear}"
              exit 0
            fi
          fi
          exit 0
        else
          echo ""
          echo -e "\nExiting Uninstall Utility...${CClear}"
          sleep 1
          return
        fi
    fi
  done
}

# -------------------------------------------------------------------------------------------------------------------------
# vlogs is a function that calls the nano text editor to view the TAILMON log file

vlogs()
{
  export TERM=linux
  nano +999999 --linenumbers $logfile
  timer=$timerloop
  trimlogs
}

# -------------------------------------------------------------------------------------------------------------------------
# trimlogs will cut down log size (in rows) based on custom value

trimlogs()
{
  if [ "$logsize" -gt 0 ] && [ -f "$logfile" ]
  then
      currlogsize="$(wc -l "$logfile" | awk '{ print $1 }')" # Determine the number of rows in the log

      if [ "$currlogsize" -gt "$logsize" ] # If it's bigger than the max allowed, tail/trim it!
      then
          if tail -n "$logsize" "$logfile" > "${logfile}.tmp"; then
            mv "${logfile}.tmp" "$logfile"
          else
            rm -f "${logfile}.tmp" # No room for the copy, so the log stays as it is
          fi
      fi
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# checklogtrim trims the log at the first check of the monitoring loop, and every 6 hours after that

checklogtrim()
{
  nowepoch="$(date +%s)"
  if [ "$logtrimtime" -gt "$nowepoch" ] || [ $((nowepoch - logtrimtime)) -ge 21600 ]; then
    trimlogs
    logtrimtime="$nowepoch"
  fi
}

# -------------------------------------------------------------------------------------------------------------------------
# saveconfig saves the tailmon.cfg file after every major change, and applies that to the script on the fly

saveconfig()
{
   { echo 'track='$track
     echo 'keepalive='$keepalive
     echo 'timerloop='$timerloop
     echo 'logsize='$logsize
     echo 'autostart='$autostart
     echo 'schedule='$schedule
     echo 'schedulehrs='$schedulehrs
     echo 'schedulemin='$schedulemin
     echo 'updatetm='$updatetm
     echo 'updatets='$updatets
     echo 'amtmemailsuccess='$amtmemailsuccess
     echo 'amtmemailfailure='$amtmemailfailure
     echo 'ratelimit='$ratelimit
     echo 'tsoperatingmode="'"$tsoperatingmode"'"'
     echo 'persistentsettings='$persistentsettings
     echo 'exitnode='$exitnode
     echo 'advroutes='$advroutes
     echo 'accroutes='$accroutes
     echo 'sshenable='$sshenable
     echo 'tsresetup='$tsresetup
     printf 'precmd="%s"\n' "$(shellescape "$precmd")"
     printf 'args="%s"\n' "$(shellescape "$args")"
     printf 'preargs="%s"\n' "$(shellescape "$preargs")"
     echo 'routes="'"$routes"'"'
     printf 'customcmdline="%s"\n' "$(shellescape "$customcmdline")"
   } > $config
   echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: TAILMON config has been updated." >> $logfile

   if [ -f $config ]; then
     source $config
   fi
}

# -------------------------------------------------------------------------------------------------------------------------
# Begin main commandline switch logic
# -------------------------------------------------------------------------------------------------------------------------

# Remove Maintenance Mode file lock
rm -f /jffs/addons/tailmon.d/updating.txt >/dev/null 2>&1

# The tailmon alias already has -screen -now, so a switch typed after it is used instead
if [ "$1" == "-screen" ] && [ "$2" == "-now" ] && [ $# -gt 2 ]; then
  shift 2
fi

# Versions before 1.4.7 restart into Setup after an update; go to the main screen instead, as restarttailmon does
if [ "$1" == "-setup" ] && [ -z "$tailmonstarted" ] && [ -f "$config" ] && tailscaleready && startedbyupdate; then
  export tailmonstarted=1
  restarttailmon
fi
export tailmonstarted=1 # Tells the next start that this version, not an older one, restarted it

# Remove color before the update checks, which build their banners with the color variables
if [ "$1" == "-bw" ] || [ "$2" == "-bw" ]
  then
    blackwhite
fi

# Check for updates, unless this only opens the SCREEN session, where TAILMON checks for itself
if [ "$1" != "-screen" ]; then
  updatecheck
  betacheck
fi

if [ "$1" = "amtmupdate" ]
then
    shift
    ScriptUpdateFromAMTM "$@"
    exit "$?"
fi

# Check and see if any commandline option is being used
if [ $# -eq 0 ]
  then
    clear
    exec sh /jffs/scripts/tailmon.sh -noswitch
    exit 0
fi

# Check and see if an invalid commandline option is being used (email switch added by Rung)
if [ "$1" == "-h" ] || [ "$1" == "-help" ] || [ "$1" == "-setup" ] || [ "$1" == "-bw" ] || [ "$1" == "-noswitch" ] || [ "$1" == "-screen" ] || [ "$1" == "-now" ] || [ "$1" == "-email" ] || [ "$1" == "-autoupdate" ]
  then
    clear
  else
    clear
    echo ""
    echo "TAILMON v$version"
    echo ""
    echo "Exiting due to invalid commandline options!"
    echo "(run 'tailmon.sh -h' for help)"
    echo ""
    echo -e "${CClear}"
    exit 0
fi

# Check to see if the help option is being called
if [ "$1" == "-h" ] || [ "$1" == "-help" ]
  then
  clear
  echo ""
  echo "TAILMON v$version Commandline Option Usage:"
  echo ""
  echo "tailmon"
  echo "tailmon -h | -help"
  echo "tailmon -setup"
  echo "tailmon -bw"
  echo "tailmon -screen"
  echo "tailmon -screen -now"
  echo ""
  echo " tailmon on its own (opens the running tailmon screen session, or starts one)"
  echo " -h | -help (this output)"
  echo " -setup (displays the setup menu)"
  echo " -bw (runs tailmon in monochrome mode)"
  echo " -screen (runs tailmon in screen background)"
  echo " -screen -now (runs tailmon in screen background immediately)"
  echo ""
  echo -e "${CClear}"
  exit 0
fi

# Rung: added email switch
if [ "$1" == "-email" ]
  then
  amtmemailfailure=1
  sendmessage 1 "Tailmon email requested"
  exit 0
fi

# Check to see if autoupdate is being called
if [ "$1" == "-autoupdate" ]
  then
    # Grab the TAILMON config file and read it in
    if [ -f $config ]; then
      source $config
    else
      initialsetup
    fi

    autoupdate
    exit 0
fi

# Check to see if the -now parameter is being called to bypass the screen timer
if [ "$2" == "-now" ]
  then
    bypassscreentimer=1
fi

# Check to see if the setup option is being called
if [ "$1" == "-setup" ]
  then
    # Create the necessary folder/file structure for tailmon under /jffs/addons
    if [ ! -d "/jffs/addons/tailmon.d" ]; then
      mkdir -p "/jffs/addons/tailmon.d"
    fi
    logoNM
    vsetup
    # Ending here would close TAILMON's own SCREEN session (its first window), so open the main screen instead
    case "$STY/$WINDOW" in
      *.tailmon/0) if tailscaleready; then exec sh /jffs/scripts/tailmon.sh -noswitch; fi ;;
    esac
    exit 0
fi

# Check to see if the screen option is being called and run operations normally using the screen utility
if [ "$1" == "-screen" ]
  then
    if ! tailscaleready; then
      clear
      monitoringblocked
      # With -now someone is at the keyboard, so open Setup; an autostart at boot just ends
      if [ "$bypassscreentimer" == "1" ]; then
        sleep 1
        exec sh /jffs/scripts/tailmon.sh -setup
      fi
      exit 1
    fi

    if [ ! -f "/opt/sbin/screen" ]; then
      clear
      echo -e "${CYellow}WARNING: The Entware 'screen' package is missing, so TAILMON can't run in a SCREEN session.${CClear}"
      if [ "$bypassscreentimer" == "1" ]; then
        sleep 3
        exec sh /jffs/scripts/tailmon.sh -noswitch
      fi
      exit 1
    fi

    /opt/sbin/screen -wipe >/dev/null 2>&1 # Kill any dead screen sessions
    sleep 1
    ScreenSess=$(/opt/sbin/screen -ls | grep "tailmon" | awk '{print $1}' | cut -d . -f 1)
      if [ -z $ScreenSess ]; then
        if [ "$bypassscreentimer" == "1" ]; then
          /opt/sbin/screen -dmS "tailmon" $apppath -noswitch
          sleep 1
          /opt/sbin/screen -r tailmon
          exit 0
        else
          clear
          echo -e "${CClear}Executing ${CGreen}TAILMON v$version${CClear} using the SCREEN utility..."
          echo ""
          echo -e "${CClear}IMPORTANT:"
          echo -e "${CClear}In order to keep TAILMON running in the background,"
          echo -e "${CClear}properly exit the SCREEN session by using: ${CGreen}CTRL-A + D${CClear}"
          echo ""
          /opt/sbin/screen -dmS "tailmon" $apppath -noswitch
          sleep 5
          /opt/sbin/screen -r tailmon
          exit 0
        fi
      else
        if [ "$bypassscreentimer" == "1" ]; then
          sleep 1
        else
          clear
          echo -e "${CClear}Connecting to existing ${CGreen}TAILMON v$version${CClear} SCREEN session...${CClear}"
          echo ""
          echo -e "${CClear}IMPORTANT:${CClear}"
          echo -e "${CClear}In order to keep TAILMON running in the background,${CClear}"
          echo -e "${CClear}properly exit the SCREEN session by using: ${CGreen}CTRL-A + D${CClear}"
          echo ""
          echo -e "${CClear}Switching to the SCREEN session in T-5 sec...${CClear}"
          echo -e "${CClear}"
          spinner 5
        fi
      fi
    /opt/sbin/screen -dr $ScreenSess
    exit 0
fi

# Check to see if the noswitch  option is being called
if [ "$1" == "-noswitch" ]
  then
    clear #last switch before the main program starts

    if ! tailscaleready; then
      monitoringblocked
      sleep 1
      exec sh /jffs/scripts/tailmon.sh -setup
      exit 1
    fi

    if [ ! -f $config ]; then
      initialsetup
    else
      source $config
    fi

    #Display TAILMON Update Log Notifications
    if [ "$track" = "0" ]; then
      if [ "$UpdateNotify" != "0" ]
        then
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: New TAILMON STABLE TRACK v$DLversion available for download/install." >> $logfile
      fi
    fi

    if [ "$track" = "1" ]; then
      if [ "$BUpdateNotify" != "0" ]
        then
          echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: New TAILMON BETA TRACK v$Bversion available for download/install." >> $logfile
      fi
    fi
fi

# A direct monochrome launch also enters Monitoring Mode without using -noswitch.
if [ "$1" == "-bw" ] || [ "$1" == "-now" ]; then
  if ! tailscaleready; then
    clear
    monitoringblocked
    sleep 1
    exec sh /jffs/scripts/tailmon.sh -setup
    exit 1
  fi
fi

# -------------------------------------------------------------------------------------------------------------------------
# Begin TAILMON Main Loop
# -------------------------------------------------------------------------------------------------------------------------

#DEBUG=; set -x # uncomment/comment to enable/disable debug mode
#{              # uncomment/comment to enable/disable debug mode

# Create the necessary folder/file structure for tailmon under /jffs/addons
if [ ! -d "/jffs/addons/tailmon.d" ]; then
  mkdir -p "/jffs/addons/tailmon.d"
fi

# Add the tailmon alias, which opens the SCREEN session, or replace an older one; an alias of the user's own is left alone
wantedalias="alias tailmon=\"sh /jffs/scripts/tailmon.sh -screen -now\" # added by tailmon"
currentalias="$(grep '^alias tailmon=' /jffs/configs/profile.add 2>/dev/null)"
if [ -z "$currentalias" ]; then
  echo "$wantedalias" >> /jffs/configs/profile.add
elif [ "$currentalias" != "$wantedalias" ] && ! echo "$currentalias" | grep -qv '# added by tailmon$'; then
  sed -i '/^alias tailmon=/d' /jffs/configs/profile.add
  echo "$wantedalias" >> /jffs/configs/profile.add
fi

if [ ! -f "/opt/bin/timeout" ] || [ ! -f "/opt/sbin/screen" ]; then
  installdependencies
fi

if [ -f "/opt/bin/timeout" ] # If the timeout utility is available then use it and assign variables
  then
    timeoutcmd="timeout "
    timeoutsec="10"
    timeoutlng="60"
  else
    timeoutcmd=""
    timeoutsec=""
    timeoutlng=""
fi

inmonitor=1
while true; do

  clear

  # Grab the TAILMON config file and read it in
  if [ -f $config ]; then
    source $config
  else
    initialsetup
  fi

  while [ -f /jffs/addons/tailmon.d/updating.txt ]; do
    clear
    echo -e "${CGreen}[TAILMON is in Maintenance Mode]${CClear}"
    echo ""
    echo -e "Trying again in 30 seconds..."
    echo ""
    spinner 30
  done

  checklogtrim
  selfsigcheck
  if [ "$selfsigrestart" -eq 1 ]; then
    sleep 2
    exec sh /jffs/scripts/tailmon.sh "$@"
  fi

  if [ -f "/opt/bin/tailscale" ]; then
    tsinstalled=1

    if [ $keepalive -eq 1 ]; then
      keepalivedisp="Yes"
    else
      keepalivedisp="No"
    fi

    if [ "$amtmemailsuccess" == "0" ] && [ "$amtmemailfailure" == "0" ]; then
      amtmdisp="${CDkGray}Disabled        "
    elif [ "$amtmemailsuccess" == "1" ] && [ "$amtmemailfailure" == "0" ]; then
      amtmdisp="${CGreen}Success         "
    elif [ "$amtmemailsuccess" == "0" ] && [ "$amtmemailfailure" == "1" ]; then
      amtmdisp="${CGreen}Failure         "
    elif [ "$amtmemailsuccess" == "1" ] && [ "$amtmemailfailure" == "1" ]; then
      amtmdisp="${CGreen}Success, Failure"
    else
      amtmdisp="${CDkGray}Disabled        "
    fi

    rldisp=""
    if [ "$amtmemailsuccess" = "1" ] || [ "$amtmemailfailure" = "1" ]
      then
        if [ "$ratelimit" = "0" ]; then
          rldisp="| ${CRed}RL"
        else
          rldisp="| ${CClear}RL: ${CGreen}$ratelimit/h"
        fi
    fi

    tzone=$(date +%Z)
    tzonechars=$(echo ${#tzone})

    if [ $tzonechars = 1 ]; then tzspaces="        ";
    elif [ $tzonechars = 2 ]; then tzspaces="       ";
    elif [ $tzonechars = 3 ]; then tzspaces="      ";
    elif [ $tzonechars = 4 ]; then tzspaces="     ";
    elif [ $tzonechars = 5 ]; then tzspaces="    "; fi

    tsver=$(tailscale version | awk 'NR==1 {print $1}') >/dev/null 2>&1
    if [ -z "$tsver" ]; then tsver="0.00"; fi

    selfsigbanner

    #Display tailmon Update Notifications
    if [ "$track" = "0" ]; then
      if [ "$UpdateNotify" != "0" ]
        then
          echo -e "$UpdateNotify"
      fi
    fi

    if [ "$track" = "1" ]; then
      if [ "$BUpdateNotify" != "0" ]
        then
          echo -e "$BUpdateNotify"
      fi
    fi

    #Display tailmon client header
    echo -en "${InvGreen} ${InvDkGray} TAILMON - v$version - [${selfsigcolor}${selfsigword}${CClear}${InvDkGray}]"
    printf "%$((24 - ${#version} - ${#selfsigword}))s" ""
    echo -e "${CWhite}Operations Menu ${InvDkGray}           $tzspaces$(date +"%a %b %d, %Y %H:%M:%S %Z %z") ${CClear}"
    echo -e "${InvGreen} ${CClear} ${CGreen}(R)${CClear}e-${CGreen}(S)${CClear}tart / S${CGreen}(T)${CClear}op Tailscale Service              ${InvGreen} ${CClear} ${CGreen}(C)${CClear}onfiguration Menu / Main Setup Menu $rldisp${CClear}"
    echo -e "${InvGreen} ${CClear} Tailscale Connection ${CGreen}(U)${CClear}p / ${CGreen}(D)${CClear}own                   ${InvGreen} ${CClear} ${CGreen}(L)${CClear}og Viewer / Trim Log Size (rows): ${CGreen}$logsize${CClear}"

    if [ "$tsoperatingmode" == "Custom" ]; then
      echo -e "${InvGreen} ${CClear} Custom ${CGreen}(O)${CClear}peration Mode Settings                     ${InvGreen} ${CClear} ${CGreen}(K)${CClear}eep Tailscale Service Alive: ${CGreen}$keepalivedisp${CClear}"
    else
      echo -e "${InvGreen} ${CClear} ${CDkGray}Custom (O)peration Mode Settings${CClear}                     ${InvGreen} ${CClear} ${CGreen}(K)${CClear}eep Tailscale Service Alive: ${CGreen}$keepalivedisp${CClear}"
    fi
    echo -e "${InvGreen} ${CClear} ${CGreen}(A)${CClear}MTM Email Notifications: $amtmdisp         ${InvGreen} ${CClear} Ti${CGreen}(M)${CClear}er Check Loop Interval: ${CGreen}${timerloop}sec${CClear}"
    echo -e "${InvGreen} ${CClear}${CDkGray}--------------------------------------------------------------------------------------------------------------${CClear}"
    echo ""
    echo -en "${InvDkGray}${CWhite}Tailscale Service v"
    printf "%-8s" $tsver
    echo -e "                                                                                    ${CClear}"
    /opt/etc/init.d/S06tailscaled check
    tsservice=$?

    echo ""
    echo -e "${InvDkGray}${CWhite}Tailscale Connection Status:                                                                                   ${CClear}"
    tsstatusflag "$tsver"
    tailscale status $statusflag
    tsstatus=$?
    echo ""

    if [ "$tsoperatingmode" == "Userspace" ]; then
      echo -e "${InvDkGray}${CWhite}Tailscale Service Options (Userspace Mode)                                                                     ${CClear}"
      echo -e "${CWhite}ARGS: ${CGreen}$args"
      echo -e "${CWhite}PREARGS: ${CGreen}$preargs"
    elif [ "$tsoperatingmode" == "Kernel" ]; then
      echo -e "${InvDkGray}${CWhite}Tailscale Service Options (Kernel Mode)                                                                        ${CClear}"
      echo -e "${CWhite}PRECMD: ${CGreen}$precmd"
      echo -e "${CWhite}ARGS: ${CGreen}$args"
      echo -e "${CWhite}PREARGS: ${CGreen}$preargs"
    elif [ "$tsoperatingmode" == "Custom" ]; then
      echo -e "${InvDkGray}${CWhite}Tailscale Service Options (Custom Mode)                                                                        ${CClear}"
      echo -e "${CWhite}PRECMD: ${CGreen}$precmd"
      echo -e "${CWhite}ARGS: ${CGreen}$args"
      echo -e "${CWhite}PREARGS: ${CGreen}$preargs"
    fi

    echo ""
    echo -e "${InvDkGray}${CWhite}Tailscale Connection Commandline                                                                               ${CClear}"

    if [ "$tsoperatingmode" == "Custom" ]; then
      echo -e "${CWhite}${CGreen}$customcmdline${CClear}"
    else
      if [ $exitnode -eq 1 ]; then exitnodecmd="--advertise-exit-node "; else exitnodecmd=""; fi
      if [ $advroutes -eq 1 ]; then advroutescmd="--advertise-routes=$routes "; else advroutescmd=""; fi
      if [ $accroutes -eq 1 ]; then accroutescmd="--accept-routes"; else accroutescmd=""; fi
      if [ $sshenable -eq 1 ]; then sshcmd=" --ssh"; else sshcmd=""; fi
      echo -e "${CWhite}${CGreen}$exitnodecmd$advroutescmd$accroutescmd$sshcmd${CClear}"
    fi
    echo ""
    #read -rsp $'Press any key to continue...\n' -n1 key

  else
    echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Tailscale binaries not found. Please investigate." >> $logfile
    tsinstalled=0
    exec sh /jffs/scripts/tailmon.sh -setup
  fi

  #Determine if a TAILMON autoupdate has happened and restart script
  if [ -f /jffs/addons/tailmon.d/updated.txt ]
    then
      printf "\33[2K\r"
      printf "${CGreen}\r[Replacing TAILMON with Latest Version]"
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - INFO: Replacing TAILMON with latest version." >> $logfile
      sleep 1
      rm -f /jffs/addons/tailmon.d/updated.txt >/dev/null 2>&1
      exec sh /jffs/scripts/tailmon.sh
      exit 0
  fi

  #Determine if S06tailscaled service settings have changed
  if [ $tsinstalled -eq 1 ] && [ $persistentsettings -eq 1 ]; then

    s06now="$(s06state)"
    s06want="$(shellescape "$args")"
    if [ "$tsoperatingmode" == "Kernel" ]; then s06want="$s06want|modprobe tun"; fi
    if [ "$tsoperatingmode" == "Custom" ]; then s06want="$s06want|$(shellescape "$precmd")|$(shellescape "$preargs")"; fi

    # Settings that the last repair couldn't get right are not tried again until something changes them
    if [ "$s06now" != "$s06want" ] && [ "$s06now" != "$s06left" ]; then
      printf "\33[2K\r"
      printf "${CGreen}\r[Tailscale Service settings out-of-sync]"
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Tailscale Service settings are out-of-sync." >> $logfile
      sleep 1

      tsdown
      stopts

      #make mods to the S06tailscaled service for Userspace mode
      if [ "$tsoperatingmode" == "Userspace" ]; then
        applyuserspacemode
      #make mods to the S06tailscaled service for Kernel mode
      elif [ "$tsoperatingmode" == "Kernel" ]; then
        applykernelmode
      #make mods to the S06tailscaled service for Custom mode
      elif [ "$tsoperatingmode" == "Custom" ]; then
        applycustomchanges
      fi

      s06left="$(s06state)"
      if [ "$s06left" == "$s06want" ]; then s06left="none"; fi

      printf "\33[2K\r"
      printf "${CGreen}\r[Tailscale Service settings synced]"
      echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Tailscale Service settings synced." >> $logfile
      sleep 1

      startts
      tsup

      echo ""
      sendmessage 1 "Tailscale Service settings out-of-sync"
      resettimer=1
    fi

  fi

  #Determine if Tailscale service is down
  if [ "$tsstatus" -eq 0 ]; then
    tsretrywait=0
    tsdownmailed=0

  elif [ "$resettimer" == "1" ]; then
    : # Tailscale was just restarted to sync its settings, so this status is out of date

  elif [ "$tsretrywait" -eq 1 ]; then
    # Still down right after a restart: let the timer run before the next try
    tsretrywait=0

  elif [ "$tsinstalled" -eq 1 ] && [ "$keepalive" -eq 1 ]; then

    printf "\33[2K\r"
    printf "${CGreen}\r[Tailscale Status producing errors...Restarting services]"
    echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - ERROR: Tailscale Status producing errors. Restarting services." >> "$logfile"

    sleep 1
    tsdown
    stopts
    startts
    tsup

    resettimer=1
    tsretrywait=1
    echo ""
    # One email for each outage, not one for every try
    if [ "$tsdownmailed" -eq 0 ]; then
      sendmessage 1 "Tailscale Service Restarted"
      tsdownmailed=1
    fi
  fi

  #Determine if router rebooted
  #uptime=$(awk '{printf("%03dd %02dh %02dm %02ds\n",($1/60/60/24),($1/60/60%24),($1/60%60),($1%60))}' /proc/uptime)
  uptimedays=$(awk '{printf("%1d\n",($1/60/60/24))}' /proc/uptime)
  uptimehrs=$(awk '{printf("%1d\n",($1/60/60%24))}' /proc/uptime)
  uptimemins=$(awk '{printf("%1d\n",($1/60%60))}' /proc/uptime)

  if [ $uptimedays -eq 0 ] && [ $uptimehrs -eq 0 ] && [ $uptimemins -le 10 ] && [ $routerboot -eq 0 ]; then
    # Router must have rebooted and send a notification
    printf "\33[2K\r"
    printf "${CGreen}\r[Router appears to have been restarted]"
    echo -e "$(date +'%b %d %Y %X') $($timeoutcmd$timeoutsec nvram get lan_hostname) TAILMON[$$] - WARNING: Router appears to have been unexpectedly restarted." >> $logfile
    sleep 1
    echo ""
    sendmessage 1 "Router has been restarted"
    routerboot=1
  fi

  #display a standard timer
  if [ "$resettimer" == "0" ]; then
    timer=0
    while [ $timer -ne $timerloop ]
      do
        timer=$(($timer+1))
        preparebar 46 "|"
        progressbaroverride $timer $timerloop "" "s" "Standard"
        if [ "$resettimer" == "1" ]; then timer=$timerloop; fi
      done
  fi
  resettimer=0

done

exit 0

#} #2>&1 | tee $LOG | logger -t $(basename $0)[$$]  # uncomment/comment to enable/disable debug mode
#Signature: sigmon/1 project=TAILMON file=tailmon.sh version=1.4.7 sig=ecdsa-p384-sha384 key=sha256:373d67903a61dcaf45cac1bd1af69561a24f1497a744e8cc36b732b124cf995a pq=ML-DSA-87 pqkey=sha256:18a1b9ba7caff5565121beb48df032863c94acce406b3eb79374b04b8ade50de
#Signed: 2027-01-02 04:26:16 UTC (v1.4.7)
#-----BEGIN ML-DSA-87 SIGNATURE-----
#vWF+IKnDHnulvm73KF8VkyfVXSWVdBSa7qzyEw3hvaE/KRKuiYwc/golOmMHW8DG
#Jd6v5vdsw9Db6aP4j7eLzM4Qe9ZXO654hPQenDbM+PSvXSgXxIiYiNJZN7DG4A6J
#P8GQxWJZS3S13yXhoy6IcF7CLIGdzPIAWAT8GAnTtCc65j1F7LfbMDPtXZYtpNKk
#zUqT5O9Tq4HVv0nXi7By65zgobTSD7utUH44wbECuihf0DPdp7RYnUBfPUcwCV74
#YeJ776XsisNetjYcYiwhlyF72O9aqHKsbeO2NcvF2MRM7C2mxm5g7f0p9J53w3rz
#NVSSEz3di33Y9sWNwnjQ1toOkgvWLRA31tpvj05JxXLVoxhu6VEaoLfffbjJ5+u9
#HaMediepaTv/wKvvbBmynIf+JJk4ZTDkB5F2EgORq5wms83XrOTmDWpKsUk6XsdY
#YcnxKx9L4uIrV17h1WOracp1paDmTs5PYIh9AhdtpWd71gXWEEC3z55mxMNsgM4K
#GgDU7KRpdXBBBXMZUeCZ9uZIhivR18izlhen7j63Q5gbCfUZZKUR7EkJmKnlyjQC
#J4iNMD1y05vctleJoMIFipeGun0cElXpYoTFGrKfA5d52laSbxL2dLI4EQwMq/iC
#pQ8YwFfvrPnsG2t0/4tj9VNmoVOe5ZJDdMTUGz261uouSS+8oo2lebPqMIRZYys/
#lAbA1vqlnz7M2r1+xV8QMjVe0S9BCcrDL+OvKo/MyKI6SiHlNXCpFoS+mZjJPmux
#MWgVeieQKXL44CTbOaLLKKxSmUmx7cHc3FcldvsHTfKux3t3yXb9SzqGHXh/NGou
#CzBXqN4UdbjGlj4NrSzZFR2S8RE8BXoRmB0orTIbbapkGV+jolIvC8PLGA4m3kCT
#fBqw/911q9LsL7hWkKIOZGCcNUGWbGou3rEBqdKh/OZuHy8iXeGHOzN18ZQ9KxMW
#841RasaOqOt2NZYVJvQIotXzdIUrq0XBpYlEYFXCQo4IK9o0b35+oMjfTCKhRccA
#KcZB1UIO7/Uk3Q38oKhXar3WpYdqU2WCuyIXoM9XXnS/M9siSJwnsdwWxETmXMBy
#RMPHPeg/TZMEkmkEJeb+m3vdxpWrdgiNFLVYhaZpw1NifZ6GYLTgn24FI7gwXlNO
#tkRloqsragnEUby573whHj5N68m3pI2BAMYRIYT7f3KGGultaLJ2uP3lqM35yvYO
#t1XVGSmKb8VRQ0wdLGiHsGjDJWgJ1N5SmqizASNwUrH7Pbgd8qoiYUF8B220vAXH
#CIoLWRlNi+nzPq9s0uhHtHQJGJC52+gGCnNz2vv0rkvdwOBqXHxZgsfPw67x3Xbd
#kPaQRBe/ira4elTFCCkQj5aAZPlII5/10YiABOrD7Ucsp/MrXkFoKOTwWB90NvqI
#x1y9JUgkn8F4j1jYYnUxubUA2NUZ/i6Bc9vLCF1N7CVwJfD2iYK8p2WaZrA/bpvb
#tuQEsKoSYaj+Eqetw+1TT+W3cwlXw23i3gDfL3kAg0iUmdN4oJW92ldBvxiig6Q4
#WmQGrVKCCEWcMWJgpTee8gDmTCdd9Z2fk2OWFzzTzsWSnBVOBcpReMrjI0i2oKvS
#UQeMeVIE1dB2uooNYXHQCbXHHXigx2IEZ54deAjhGl1WM9D5f0k/FH3eO4U58eDd
#UJ+X5mwgtXt7hbmqhVHgECWNIHGTe5yOuzajpNdd0hIjySysD8hl4fE5VThMgdel
#slbEXSIhwQDOSYdaYdAsqmRSg5NcwkBjvA3TEJLTFBf1snQER24ovG8oqZU109Uk
#+IELb5U3zf+sj4NDjgyDTOWMEVBHh1Gf/Mze72ZJhGsu1uPVD3tTw+J1y/HXQd//
#aSWl7yqux0abue3Ugu68KrS1wnmSv0Lv9r1m3zNQ8PmhiF1KhKXRom6ZAguKMwhg
#AiIXLNYPS28dvZhdHEdRjNchenBXQABRTQg0Ro9l0w6x3SjfJcMz+mjI5238fKyI
#A5sFXfwi8cKfHyzKz0aprMBuTZebiXklKNnO8JM5XiSCpFTh255yAFxPecLxB8gV
#qArTeRpe67Qnbq86CmJOsSsysMRTSyzKftS96t8bTso/DeFG7AuZ48uJs2poiBRK
#prpR5gnYxh84jzq5Dhzhf9s57ftCkPHpHp1biEo9/9sRV0to/slhcB+UAFU4sDSo
#WiE7vc7PTh+9DZnEIVTRX/sA3YYfHJR98p7rs2cxP8T7fW60Uo6JQODRTBPcxr9+
#SpjMYUMmChVJdqWJ/qZgLCmp8xmOI1c2gJrteF7+NugbJSX+ScgCrxY1RmHjlfM7
#mz5e6bY8vF2uWvOylH+oYxijpOtvUsuE4xNvBH/a2+q9yG+IvzdLttEAj70YUJjR
#o57KWlWy1DLPsen9bzbNpnSw9VkZGAJd7FmDcl7VzzSUkTArpxyA3QT1KWFpqqKU
#r+sL/1eqx3YulZ/SHaKvljZIpB1y8f06yPjhjmX1jhZcdAPMyw++SB9VmT4ZlMGB
#fb9fF558HMhSGYisj+q4QU+ENdf/ztIQtH35z0OsRDnC+7rL8EG1pg3BUV4mJ9Ur
#lFVcpkvDarM4Lnw8ss1WwM3Qo+u3nNwtbLkfsJOxDre8OhbnF75dpOdWpu8wkf44
#W5h8p4cxcbLBQbi0zXgxlo2RXnqlPyJGHcSa/lhVrlfqKOl1hWWir0/hlghezK7T
#trpgzX55Lyy4IYWBJHK537jJZQEwBuQU56ruqRzBJWEkgESQyhJLWdd0W4w+mFda
#SyHKw+rglwYu/smLcTUcLaaE3q1fvltKGmEnM9lHGgDBkqqGi7ZisajRv/FMjhSV
#OcbbHNAdOe3W4R3zLN0S0Tv1fc12ZXO9T91S5WAlUC6pkOy7znyx+ALW2rMB5s8n
#UdaTaDGvoEyYX2vj/iXBsZVRbgao+risAzJdmKpVAmmoiOWxm6aZjgp1b+PpOTcR
#j2vJpfGAd77gNUwaXQU8pEmaOe4mBCfJe68c7Lj3N85x+INlUOQi6AangrYBE+cj
#Z6Gej4hwdhHmRFQwCpKuL8eWVuwPtj4cIxbp56QNqmrOIUoJz1V9/1lm+SveJR0J
#C9XEO2r49ib1aTAgUEiPFiRxemTVPHb/Zh3apEsS2ccYIgysKBWeRzUOChZW4UIB
#IA9z/arsLQ/+fXSMGqnQP6NTy/8HDIw1iU247OUYfDpFL6YtBVQgg/Wgeelt8qMD
#EazkCWs0P87Y8Vkk8qerSLDPBIxoKUiY0ycvAxiRpBtVL9i44vxAnqVpbLxrn1+K
#ZD+VIg+aWFiN6ANwQqKq14dcrTXo0WXL6wAdnzIwNhicHOJKEu4fM0WttfmCfspI
#ZbF4WSg8G88bv3GEbOknd0SOQa4TPdshkPdxM2gfLwZo7HKQrdvBSLOETYd1/RuO
#yKUzgfhkJPKkCxLuHc7gSzzqFiiqMX9t4UwiXB1wrIwOAF0l5fnGVPeBIAwB7YLG
#8qcJyQR1ZLS4KKk3/Q6CwcDwwu7oLzfUx/NFOSGlhdNeX9a+HQMGl9HrONUI3PiB
#gnuSdofp5zvkFC5aPl8LkB7qmBBR295ZHRD+RX8l1UTO5JrTTRD+NEeUZ9tESXV9
#UElYAMNrjPXIb73WaCC+NQjT5sfstm+H4EZAq9vJFtz8kqWKjEj39souVlWs4BWc
#ZONCdpzTItiJnWfNSZaqXHBUpFgW2xfMMzrlSRz2QAeAwg5vKpO5z6INYnUshis/
#860nXjA0d74WqP8Twx8NvO0d5a8TIeYgsT34+f0FTffpyWwDv4aN0TBkx+03NwCn
#4UWOVINKCOs65i325F8c9N1QifgwgmeSs7iGdWuCD+Nx1Lvqn1aa33tBbOHfuTU2
#YRU/UKmpjOTWFi4k11bagvQuXrUSpLL8NjlkPxbQzQZyQ3kMT0Gg4OkAkkgLlW59
#u4GNG1uO486ATD9uAcXZBfNyToEic+ptf1xd7R3zdULjyxXdfdHgGnG3OHMHnUnc
#1R/wblNYYVvvig7y4IBhi8YK9m7juI3FrOYvqyZV0tHV0DPV3wjlG1sKfXM42UpV
#GkbNOhx8Hv86niZs906Fi9IiW91kkN4DG75NNewrtzG+C/YJG4ty18pGpg1W27yj
#R8Lwfe1LZD/tgFTtqAZRoq+PI02vKahS/YS1+2Sc0YAhj3eh69HNbFJ+MPViWGdN
#gI1zra5+FLKi9XyCaBfxXXLepxFg+/gCRFdjzYs6kXhrLTXhlHsMDUaAqHIBnppR
#P+W+3d4a6DtXhBx7W6j03tt5jRVKuVYJmSmhTf0Af6ZzhuanxCa2xz5OXLDU5jYI
#cP4MspnmlahdxZa+xzrQFRPKy+pHdKRa/C9F/3GYOMVCIDtZbJKz94xfwvTqTnOG
#E86GSIdxtMANxaE9yDq8dUmd1QuQ5KiBdQfuf8phUjSNDkEi73tY7LSObbjesgQs
#OlAbY3kJ/K7JhBAzCyTN0kERmS9AR9qCPIrJ+X78xUmic5XnNayo63NA7HGIof3D
#FnKQVhtNqb1z2FFvgvHWkiLVWebTSAqZJTXgsbcRQwiNI5aZTaziqTKnX6Fc0REL
#V0iR76LerSy85TpxnxZyn2OXciADb113+4BKhAEaCkD1nyc5MEkeHDs4wO2OPL3P
#idojCAA0GFD1hyI9u1ATWq82MAqQjOWc9QJ/WSHTOZolSOdo+04rtq8c0aDzUNjl
#QdtcvubuVa5HxDFW/1uv6jcDwOgzS11pbfC+V1VOGJzidEf4mRpwiUBry/AQdEF8
#ptDPeY0GgAytlj5uMJdMb+6lG+gVilz7ZdxzKVViGwsKHO3GOmmiwd2L0ht2v5js
#Pwv+m/hkTnKs8UAqlSJs20QRYlk61ochLNArMwB1nsUnsEhWvLMKTby2uC3j9uG/
#3PDiWDMr1m2ttreht9h4eQ6mFfzTutXan467PorU6t4QvcgdFIKC7O4pkhEFoqGJ
#QtC2FRAC0PJrRMs3vlE6AGoPOPdYUB4DCtxrDla7dGx5zg4vN1h8awjGc2agc0vU
#YToI155pYIws47b1BN0imTdDUXxoMKcGO25+sxnuZ86nTh6RaYZKk0pAe4oc7ejp
#c2WAuCB99qnWBrelkpqhIIrvwSiXPa4xJ0VWpidUOdXdxRk7B50MveBOtLU1zC4j
#zYNPXLnSIThXnyY9x9jWWRwqP0EexXpQRRNUg5lUpOIpisCJVPqwD2c9nnNorhCr
#RxjoQtJZakdUTdfO7Th4T9yoDeyupGsZrOLTzyDbKuCJdnflAYQnKaMlVdGVGRAu
#tPYiQLjGKeKJRQzI/A3TpT6mciDD0xM7XTavETyrDdxVKGpB4SStEjopqN2t1aiJ
#SarqiIOqsM4UPvEhZCMkzakbAQhQMxEckNOyJZBuiOuudAvsDZmOzp418xMNyRqi
#J3HS7AynRIBioCg+Sl8wgh12PtnRb2fp3eZWmwNM++F5oHCVwf7VGYzQNZNSwz7P
#QvSbaVHGNZ825z01r7b1LbnmrgdLy3TzKGYRK1ftrJu3okLNGmz+Qo7Mt6+H0h7n
#dtBJl8FtXiA5TMuFx+6qpTeCkkj8vqTee3Q0ni3eKo7CfvgMVNC65tQO1b/kz6HY
#FAv4ACZ8lLPU4deYHpUyeIZbcCMP4KLrT3Ubt7RBrPBFnb70RnY0whg6ne9LaaQT
#oGGK9gokVCX0J3ubA4RqfUFd9Y8RvZ7T66xlqbSxn8BX5xhW9JOvXt2xeEKHBo3L
#onXiRIlUIcKL+O4fbgH5LXMmjEI3ZYaMud0hsUL3roCRnTjLtZq13ykVN0QMcjZC
#mxa6yDt6H0nrXkL3dFJK32Krf8NW47wqHc36wmQsXuei0q8tjjldKn+XsqOrhMRh
#/QLDEVOn3wbfWndFkno/Yt/HZvVrv4h2b/kXrxSWXBuCjtUGst9d2U+DKPzuQEoO
#Pmyl38ovWrCbqDbhKCm923a58kW9ageaGryFwfGL9mqyn7oDIJKcOBfVXw1LRCfj
#lpHR7PKCnNfz9vnoMYGhuejlBn7DsT2lTfbCdqKG+yGR0ywuB+yZNFOO2NGC/da1
#Q3NUqM/y7G1TTbEt2XuU2B6xXYJBl2iMzvGY0bryYWMAL05piPYHETpPeXqZscDk
#Q0iXQXG5vPsTHFBig5fM/AcOWWiZvO0EJi1QscHYLTE3QK7g5vsAAAAAAAAAAAAA
#AAAAAAAAAAAAAAAGEBMYICcuNg==
#-----END ML-DSA-87 SIGNATURE-----
#-----BEGIN SIGNATURE-----
#MGYCMQDzOSAGucsH1BgDqpF1vxe2VHzqguL6xxMZ3aTrrpxR/SSVAtwv88i6gVF1
#lGPh160CMQDrKcIGHiGLGuVp8AvLOW2z+W2tYU4Uix/xQWA0Av/OudQKYd9Y8Hop
#ILShwgRA1+o=
#-----END SIGNATURE-----
