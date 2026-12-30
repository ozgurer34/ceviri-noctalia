-- Çeviri paneli için simgeli üst bar düğmesi.


barWidget.setGlyph("language")
barWidget.setTooltip("Çeviri panelini aç / kapat")

function onClick()
noctalia.togglePanel("ozgur/ceviri:main")
end
