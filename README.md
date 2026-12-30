# Çeviri (Noctalia eklentisi)

Noctalia üst barından açılan, İngilizce ↔ Türkçe çeviri paneli. Kaynak dil otomatik algılanır; uzun metinler parçalara ayrılarak sırayla çevrilir.


https://raw.githubusercontent.com/ozgurer34/ceviri-noctalia/refs/heads/main/ceviri_eklenti.webp

Bu depo **eklenti** sürümüdür. Bağımsız masaüstü uygulaması: [ozgurer34/ceviri](https://github.com/ozgurer34/ceviri)

## Gereksinimler

- Noctalia v5.8.0 (geliştirme sürümü, `plugin_api` 42)
- İnternet bağlantısı

## Kurulum

```bash
git clone https://github.com/ozgurer34/ceviri-noctalia.git ~/.local/share/noctalia/plugins/ceviri
```

Ardından Noctalia ayarlarından eklentiyi etkinleştirin ve düğmesini üst bara ekleyin.

## Gizlilik

Çevrilecek metin Google Translate'in resmî olmayan web uç noktasına (`translate.googleapis.com`) gönderilir. Parola veya gizli bilgi çevirmeyin. Bu uç nokta Google tarafından değiştirilebilir ya da kapatılabilir.
