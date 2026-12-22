local _,app=...
assert(type(BazMapSD)=="table" and BazMapSD.version==1 and BazMapSD.atlas and BazMapSD.map,
    "BazMap requires compatible BazMap SD Maps. Please update BazMapSD.")
app.atlas,app.map=BazMapSD.atlas,BazMapSD.map
if type(BazMapHD)=="table" and BazMapHD.version==1 and BazMapHD.art
    and type(BazMapHD.east)=="table" and type(BazMapHD.west)=="table" then
    app.hd=BazMapHD
    app.hdArt="Interface\\AddOns\\BazMapHD\\Art\\"
end
