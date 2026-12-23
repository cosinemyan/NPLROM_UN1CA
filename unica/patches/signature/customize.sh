CERT_PREFIX="aosp"
$ROM_IS_OFFICIAL && CERT_PREFIX="unica"

if [ ! -f "$SRC_DIR/security/${CERT_PREFIX}_platform.x509.pem" ]; then
    ABORT "File not found: security/${CERT_PREFIX}_platform.x509.pem"
fi

APPLY_PATCH "system" "system/framework/framework.jar" "$MODPATH/framework.jar/0001-Allow-CorePatch-style-SigningDetails-bypass.patch"
APPLY_PATCH "system" "system/framework/framework.jar" "$MODPATH/framework.jar/0002-Allow-CorePatch-style-APK-digest-bypass.patch"
APPLY_PATCH "system" "system/framework/services.jar" "$MODPATH/services.jar/0001-Allow-custom-platform-signature.patch"
APPLY_PATCH "system" "system/framework/services.jar" "$MODPATH/services.jar/0002-Allow-custom-OfflineLanguageModel-update.patch"

# The signature-mismatch branch labels in InstallPackageHelper differ per firmware
# (dm1q: :goto_53/:cond_73, dm2q: :goto_55/:cond_77); retarget the patch to them.
SIG_PATCH="$MODPATH/services.jar/0003-Allow-disabling-signature-verification.patch"
SIG_LABELS="$(awk '
    NF == 0 { next }
    $1 ~ /^:cond_/ && prev ~ /^goto :goto_/ { cond = $1; split(prev, p, " "); go = p[2]; at = NR }
    /"New package has a different signature: "/ && at && NR - at <= 10 { print go, cond; exit }
    { prev = $1 " " $2 }
' "$APKTOOL_DIR/system/framework/services.jar/smali_classes2/com/android/server/pm/InstallPackageHelper.smali")"
if [[ "$SIG_LABELS" =~ ^:goto_[0-9a-f]+\ :cond_[0-9a-f]+$ && "$SIG_LABELS" != ":goto_53 :cond_73" ]]; then
    SIG_RETARGETED="$(mktemp)"
    sed -e "s/:goto_53\b/${SIG_LABELS% *}/g" -e "s/:cond_73\b/${SIG_LABELS#* }/g" "$SIG_PATCH" > "$SIG_RETARGETED"
    APPLY_PATCH "system" "system/framework/services.jar" "$SIG_RETARGETED" || { rm -f "$SIG_RETARGETED"; return 1; }
    rm -f "$SIG_RETARGETED"
else
    APPLY_PATCH "system" "system/framework/services.jar" "$SIG_PATCH"
fi
unset SIG_PATCH SIG_LABELS SIG_RETARGETED

CERT_SIGNATURE="$(sed "/CERTIFICATE/d" "$SRC_DIR/security/${CERT_PREFIX}_platform.x509.pem" | tr -d "\n" | base64 -d | xxd -p -c 0)"
SMALI_PATCH "system" "system/framework/services.jar" \
    "smali_classes2/com/android/server/pm/InstallPackageHelper.smali" "replace" \
    '<init>(Lcom/android/server/pm/PackageManagerService;Lcom/android/server/pm/AppDataHelper;Lcom/android/server/pm/RemovePackageHelper;Lcom/android/server/pm/DeletePackageHelper;Lcom/android/server/pm/BroadcastHelper;)V' \
    'CONFIG_CUSTOM_PLATFORM_SIGNATURE' \
    "$CERT_SIGNATURE" \
    > /dev/null

unset CERT_PREFIX CERT_SIGNATURE
