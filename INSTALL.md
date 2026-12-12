# Установка на Windows

1. Установи настольный Spotify и [Spicetify](https://spicetify.app/docs/getting-started/).
2. Скачай Windows ZIP из [последнего релиза](https://github.com/Svertem/F_ckCencorSpotify/releases/latest).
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

Установщик добавляет задачу Windows, которая проверяет релизы при входе и раз в день. Обновление применяется при следующем запуске Spotify. Задача проверяет контрольную сумму файла с GitHub и отступает к предыдущей версии, если Spicetify не смог её применить.

Чтобы обновить вручную, распакуй свежий релиз и снова запусти `install.bat`. Для удаления расширения и задачи обновления запусти `uninstall.bat` из архива. Личные соответствия сохраняются в локальном хранилище Spotify.
