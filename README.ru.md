# switchlang

[English](README.md) | **Русский**

Переключение раскладки по Caps Lock в macOS — сразу на нажатии, без пропусков.

| Клавиша | Действие |
| --- | --- |
| Caps Lock | следующая раскладка из включённых (ABC ⇄ Russian) |
| Shift+Caps Lock | обычный Caps Lock |

## Зачем

Встроенный режим «Use the Caps Lock key to switch to and from ABC» на macOS 27.0.1
(замер на встроенной клавиатуре MacBook и на ZSA Moonlander):

- нажатия короче ~75 ms теряются целиком;
- остальные доходят до системы через ~80 ms после нажатия, раскладка меняется только на отпускании;
- в быстрой серии (~200 ms между нажатиями) часть нажатий не переключает раскладку.

Системный шорткат «Select the previous input source» тоже срабатывает только на отпускании:
первая буква после Caps уходит в старой раскладке.

## Как работает

1. `hidutil` переназначает Caps Lock в F18 на уровне HID — без задержки Caps Lock.
   Ремап применяется при старте и при подключении каждой клавиатуры.
2. Активный event tap ловит F18 key down и сразу вызывает `TISSelectInputSource`.
   F18 до приложений не доходит.
3. Пока включён Secure Input (фокус в поле пароля, например в Chrome), macOS не отдаёт клавиши
   ни event tap, ни IOHIDManager, даже если приложение с полем в фоне. На этот случай `make install`
   назначает F18 на системный шорткат «Select the previous input source»: он переключает
   на отпускании, зато работает и при Secure Input. В обычном режиме switchlang перехватывает F18
   раньше, и шорткат не срабатывает. Кто держит Secure Input:
   `ioreg -l -w0 | rg -o 'kCGSSessionSecureInputPID"=[0-9]+'`.

Замер: 89/89 нажатий, переключение в среднем через 10 ms после нажатия (максимум 26 ms).

## Сборка и установка

Нужны Xcode Command Line Tools (Swift 5.9+), macOS 13+.

```sh
make            # build/switchlang.app
make install    # ~/Applications/switchlang.app + LaunchAgent com.falaleev.switchlang
```

После `make install` дай доступ: System Settings → Privacy & Security → Accessibility → switchlang.
Агент перезапускается каждые 10 s и подхватит разрешение сам. Встроенное переключение по Caps Lock
в настройках клавиатуры лучше выключить.

Подпись по умолчанию ad-hoc: macOS привязывает разрешение к конкретной сборке, после каждой
переустановки его надо выдать заново. С настоящим сертификатом разрешение переживает пересборку:

```sh
make install SIGN_IDENTITY="Apple Development: …"
```

## Обслуживание

```sh
make status     # состояние агента в launchd
make log        # ~/Library/Logs/switchlang.log
make run        # запустить сборку в терминале (агент перед этим останови)
make uninstall  # убрать агента, приложение, ремап Caps Lock и шорткат F18
```
