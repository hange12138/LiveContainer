# move lc to working folder
mv "$archive_path.xcarchive/Products/Applications" Payload

# package, named for the app the build hands out rather than the scheme
ipa="${ipa:-$scheme.ipa}"
zip -r "$ipa" "Payload" -x "._*" -x ".DS_Store" -x "__MACOSX"
