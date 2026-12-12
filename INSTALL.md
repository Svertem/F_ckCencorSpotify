# Установка на Windows

1. Установи настольный Spotify и [Spicetify](https://spicetify.app/docs/getting-started/).
2. Скачай `F_ckCencorSpotify-v0.2.3-Windows.zip` из [релизов](https://github.com/Svertem/F_ckCencorSpotify/releases/latest).
3. Распакуй архив целиком и запусти `install.bat`.
4. Открой Spotify. В верхней панели появится кнопка **Spotify Uncensor**. Известные замены включены по умолчанию.

## Вручную

Скопируй `spotify-uncensor.js` в папку `Extensions` рядом с конфигурацией, путь к которой показывает `spicetify -c`. Запусти PowerShell и выполни:

```powershell
spicetify config extensions spotify-uncensor.js
spicetify apply
```

Если Spicetify сообщает, что нужна резервная копия клиента, выполни `spicetify backup apply`.

## Обновление и удаление

Для обновления распакуй свежий релиз и снова запусти `install.bat`. Для удаления запусти `uninstall.bat` из архива. Личные соответствия сохраняются в локальном хранилище Spotify.
