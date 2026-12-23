# Business Rules – Retail POS

1. **Transaksi & Stok**:
   - Transaksi wajib memiliki kasir login dan shift aktif (`status = open`).
   - Produk nonaktif (`is_active = false`) tidak boleh ditambahkan ke keranjang atau dijual.
   - Stok tidak boleh menjadi negatif kecuali pengaturan toko `allow_negative_stock = true` (hanya dapat diubah oleh `OWNER`).
   - Pembayaran harus >= total transaksi (`paid_amount >= total_amount`).
   - Penyimpanan transaksi dilakukan dalam **satu database transaction** (sales, sale_items, sale_payments, pengurangan stok, stock_movements, audit_logs).
   - Double-tap pada tombol bayar dicegah dengan state lock (`isSubmitting`).

2. **Snapshot Historis**:
   - Setiap `sale_items` menyimpan snapshot `product_name`, `sku`, `barcode`, `sell_price`, dan `cost_price` saat transaksi terjadi. Perubahan master produk tidak pernah mengubah transaksi historis.

3. **Keamanan & RBAC**:
   - Password dan PIN wajib di-hash (PBKDF2-HMAC-SHA256 + salt acak).
   - Hak akses divalidasi di lapisan domain/service melalui `PermissionGuard`.
   - Transaksi selesai tidak pernah dihapus (`DELETE`); pembatalan menggunakan mekanisme **Void** atau **Retur** dengan audit log dan reversal stok.

4. **Shift Kasir**:
   - Rumus saldo diharapkan: `Modal Awal + Penerimaan Tunai + Kas Masuk - Kas Keluar - Pengembalian Tunai`.
   - Shift yang sudah ditutup (`closed`) bersifat read-only.

5. **Harga Pokok Penjualan (HPP)**:
   - Menggunakan metode **Moving Weighted Average** saat pembelian/stok masuk dicatat.
