# Printer Integration – ESC/POS Thermal

## Arsitektur Abstraksi Printer
Modul printer dipisahkan dari modul POS transaksi melalui interface `ThermalPrinterTransport`:
- `BluetoothPrinterTransport` (Android Bluetooth Classic / SPP, menangani permission `BLUETOOTH_SCAN` & `BLUETOOTH_CONNECT` pada Android 12+ serta `BLUETOOTH` / `ACCESS_FINE_LOCATION` pada Android <= 11).
- `UsbPrinterTransport` (Android USB Host / OTG, menangani `UsbManager` permission request & detach event).
- `LanPrinterTransport` (TCP Socket `IP:Port`, default port `9100`, configurable timeout & reconnect).

## Ketentuan Operasional
1. **Ukuran Kertas**: Mendukung `58mm` (32 karakter/baris standar) dan `80mm` (48 karakter/baris standar).
2. **Transaksi vs Printing**: Kegagalan printer (offline, timeout, kertas habis, USB terputus) **tidak boleh** membatalkan transaksi penjualan.
3. **Print Job Queue**: Setiap perintah cetak dicatat di tabel `print_jobs` dengan status `pending`, `success`, atau `failed` agar dapat di-retry atau di-reprint tanpa membuat transaksi baru.
4. **Encoding**: Mendukung karakter ASCII / CP437 / UTF-8 fallback agar simbol dan format angka Rupiah (`Rp 10.000`) tercetak rapi.
