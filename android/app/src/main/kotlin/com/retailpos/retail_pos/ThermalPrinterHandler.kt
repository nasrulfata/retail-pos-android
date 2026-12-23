package com.retailpos.retail_pos

import android.Manifest
import android.annotation.SuppressLint
import android.app.PendingIntent
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.os.Build
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.UUID

class ThermalPrinterHandler(private val context: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "com.retailpos/printer"
        private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
        private const val ACTION_USB_PERMISSION = "com.retailpos.retail_pos.USB_PERMISSION"
    }

    private var btSocket: BluetoothSocket? = null
    private var usbConnection: UsbDeviceConnection? = null
    private var usbInterface: UsbInterface? = null
    private var usbEndpointOut: UsbEndpoint? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPairedBluetoothDevices" -> handleGetPairedBluetooth(result)
            "connectBluetooth" -> {
                val address = call.argument<String>("address") ?: ""
                handleConnectBluetooth(address, result)
            }
            "writeBluetooth" -> {
                val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
                handleWriteBluetooth(bytes, result)
            }
            "disconnectBluetooth" -> {
                closeBluetooth()
                result.success(true)
            }
            "listUsbPrinters" -> handleListUsbPrinters(result)
            "connectUsb" -> {
                val deviceName = call.argument<String>("deviceName") ?: ""
                handleConnectUsb(deviceName, result)
            }
            "writeUsb" -> {
                val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
                handleWriteUsb(bytes, result)
            }
            "disconnectUsb" -> {
                closeUsb()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun hasBluetoothConnectPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.BLUETOOTH_CONNECT
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    @SuppressLint("MissingPermission")
    private fun handleGetPairedBluetooth(result: MethodChannel.Result) {
        if (!hasBluetoothConnectPermission()) {
            result.error("PERMISSION_DENIED", "Izin Bluetooth Connect belum diberikan.", null)
            return
        }
        val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        val adapter: BluetoothAdapter? = manager?.adapter
        if (adapter == null) {
            result.error("UNSUPPORTED", "Perangkat tidak mendukung Bluetooth.", null)
            return
        }
        if (!adapter.isEnabled) {
            result.error("DISABLED", "Bluetooth belum aktif.", null)
            return
        }
        val list = adapter.bondedDevices.map { d ->
            mapOf("name" to (d.name ?: "Bluetooth Printer"), "address" to d.address)
        }
        result.success(list)
    }

    @SuppressLint("MissingPermission")
    private fun handleConnectBluetooth(address: String, result: MethodChannel.Result) {
        if (!hasBluetoothConnectPermission()) {
            result.error("PERMISSION_DENIED", "Izin Bluetooth Connect belum diberikan.", null)
            return
        }
        Thread {
            try {
                closeBluetooth()
                val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
                val adapter = manager?.adapter
                    ?: throw IOException("Bluetooth adapter tidak tersedia.")
                val device: BluetoothDevice = adapter.getRemoteDevice(address)
                val socket = device.createRfcommSocketToServiceRecord(SPP_UUID)
                adapter.cancelDiscovery()
                socket.connect()
                btSocket = socket
                result.success(true)
            } catch (e: Exception) {
                closeBluetooth()
                result.error("BT_CONNECT_ERROR", e.message ?: "Gagal koneksi Bluetooth", null)
            }
        }.start()
    }

    private fun handleWriteBluetooth(bytes: ByteArray, result: MethodChannel.Result) {
        Thread {
            try {
                val socket = btSocket
                    ?: throw IOException("Printer Bluetooth belum terhubung.")
                val stream = socket.outputStream
                stream.write(bytes)
                stream.flush()
                result.success(true)
            } catch (e: Exception) {
                result.error("BT_WRITE_ERROR", e.message ?: "Gagal mengirim data Bluetooth", null)
            }
        }.start()
    }

    private fun closeBluetooth() {
        try {
            btSocket?.close()
        } catch (_: Exception) {
        } finally {
            btSocket = null
        }
    }

    private fun handleListUsbPrinters(result: MethodChannel.Result) {
        val usbManager = context.getSystemService(Context.USB_SERVICE) as? UsbManager
        if (usbManager == null) {
            result.error("UNSUPPORTED", "USB Host tidak tersedia.", null)
            return
        }
        val list = usbManager.deviceList.values.map { d ->
            mapOf(
                "name" to (d.productName ?: "USB Device ${d.vendorId}:${d.productId}"),
                "deviceName" to d.deviceName,
                "vendorId" to d.vendorId,
                "productId" to d.productId,
                "hasPermission" to usbManager.hasPermission(d)
            )
        }
        result.success(list)
    }

    private fun handleConnectUsb(deviceName: String, result: MethodChannel.Result) {
        val usbManager = context.getSystemService(Context.USB_SERVICE) as? UsbManager
        if (usbManager == null) {
            result.error("UNSUPPORTED", "USB Host tidak tersedia.", null)
            return
        }
        val device = usbManager.deviceList.values.firstOrNull { it.deviceName == deviceName }
        if (device == null) {
            result.error("NOT_FOUND", "Perangkat USB tidak ditemukan.", null)
            return
        }
        if (!usbManager.hasPermission(device)) {
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_MUTABLE
            } else {
                0
            }
            val permissionIntent = PendingIntent.getBroadcast(
                context,
                0,
                Intent(ACTION_USB_PERMISSION),
                flags
            )
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(ctx: Context?, intent: Intent?) {
                    if (intent?.action == ACTION_USB_PERMISSION) {
                        context.unregisterReceiver(this)
                        val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                        if (granted) {
                            openUsbEndpoint(usbManager, device, result)
                        } else {
                            result.error("PERMISSION_DENIED", "Izin USB ditolak oleh pengguna.", null)
                        }
                    }
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.registerReceiver(receiver, IntentFilter(ACTION_USB_PERMISSION), Context.RECEIVER_NOT_EXPORTED)
            } else {
                context.registerReceiver(receiver, IntentFilter(ACTION_USB_PERMISSION))
            }
            usbManager.requestPermission(device, permissionIntent)
            return
        }
        openUsbEndpoint(usbManager, device, result)
    }

    private fun openUsbEndpoint(usbManager: UsbManager, device: UsbDevice, result: MethodChannel.Result) {
        try {
            closeUsb()
            var targetInterface: UsbInterface? = null
            var targetOut: UsbEndpoint? = null
            for (i in 0 until device.interfaceCount) {
                val intf = device.getInterface(i)
                for (j in 0 until intf.endpointCount) {
                    val ep = intf.getEndpoint(j)
                    if (ep.type == UsbConstants.USB_ENDPOINT_XFER_BULK &&
                        ep.direction == UsbConstants.USB_DIR_OUT
                    ) {
                        targetInterface = intf
                        targetOut = ep
                        break
                    }
                }
                if (targetOut != null) break
            }
            if (targetInterface == null || targetOut == null) {
                result.error("NO_ENDPOINT", "Endpoint cetak USB tidak ditemukan.", null)
                return
            }
            val connection = usbManager.openDevice(device)
            if (connection == null || !connection.claimInterface(targetInterface, true)) {
                result.error("OPEN_FAILED", "Gagal membuka koneksi USB.", null)
                return
            }
            usbConnection = connection
            usbInterface = targetInterface
            usbEndpointOut = targetOut
            result.success(true)
        } catch (e: Exception) {
            closeUsb()
            result.error("USB_CONNECT_ERROR", e.message ?: "Gagal koneksi USB", null)
        }
    }

    private fun handleWriteUsb(bytes: ByteArray, result: MethodChannel.Result) {
        Thread {
            try {
                val conn = usbConnection
                val ep = usbEndpointOut
                if (conn == null || ep == null) {
                    throw IOException("Printer USB belum terhubung.")
                }
                val chunkSize = 4096
                var offset = 0
                while (offset < bytes.size) {
                    val length = minOf(chunkSize, bytes.size - offset)
                    val slice = bytes.copyOfRange(offset, offset + length)
                    val written = conn.bulkTransfer(ep, slice, slice.size, 5000)
                    if (written < 0) {
                        throw IOException("Gagal menulis data ke printer USB.")
                    }
                    offset += length
                }
                result.success(true)
            } catch (e: Exception) {
                result.error("USB_WRITE_ERROR", e.message ?: "USB terputus atau gagal cetak", null)
            }
        }.start()
    }

    private fun closeUsb() {
        try {
            usbInterface?.let { usbConnection?.releaseInterface(it) }
            usbConnection?.close()
        } catch (_: Exception) {
        } finally {
            usbConnection = null
            usbInterface = null
            usbEndpointOut = null
        }
    }
}
