import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._internal();

  static final AppDatabase instance = AppDatabase._internal();

  static Database? _database;

  static const int databaseVersion = 7;
  static const String databaseName = 'pos_kue.db';

  Future<Database> get database async {
    if (_database != null) return _database!;

    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, databaseName);

    return await openDatabase(
      path,
      version: databaseVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    // Satu deklarasi waktu untuk seluruh proses pembuatan database.
    final now = DateTime.now().toIso8601String();

    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nama_kategori TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE produks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode TEXT UNIQUE,
        nama_produk TEXT NOT NULL,
        gambar_produk TEXT,
        category_id INTEGER,
        hpp INTEGER NOT NULL DEFAULT 0 CHECK(hpp >= 0),
        price INTEGER NOT NULL DEFAULT 0 CHECK(price >= 0),
        stock INTEGER NOT NULL DEFAULT 0 CHECK(stock >= 0),
        is_active INTEGER NOT NULL DEFAULT 1 CHECK(is_active IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (category_id)
          REFERENCES categories(id)
          ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE customers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nama_customer TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE profile (
        id INTEGER PRIMARY KEY CHECK(id = 1),
        nama_toko TEXT NOT NULL DEFAULT 'Toko Saya',
        alamat TEXT,
        no_hp TEXT,
        email TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE bank_accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bank_name TEXT NOT NULL,
        account_name TEXT NOT NULL,
        account_number TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1
          CHECK(is_active IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // Profil toko default.
    await db.insert('profile', {
      'id': 1,
      'nama_toko': 'Toko Saya',
      'alamat': null,
      'no_hp': null,
      'email': null,
      'created_at': now,
      'updated_at': now,
    });

    await db.execute('''
      CREATE TABLE penjualan (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice TEXT NOT NULL UNIQUE,
        customer_id INTEGER,
        jenis TEXT NOT NULL DEFAULT 'regular'
          CHECK(jenis IN ('regular', 'pre_order')),
        total_hpp INTEGER NOT NULL DEFAULT 0,
        total_price INTEGER NOT NULL DEFAULT 0,
        discount INTEGER NOT NULL DEFAULT 0,
        final_price INTEGER NOT NULL DEFAULT 0,
        
        dp_percentage REAL NOT NULL DEFAULT 0,
        dp_amount INTEGER NOT NULL DEFAULT 0,
        invoice_text TEXT,

        note TEXT,
        date TEXT NOT NULL,
        payment_status TEXT NOT NULL DEFAULT 'belum_bayar'
          CHECK(payment_status IN ('belum_bayar', 'dp', 'lunas')),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (customer_id)
          REFERENCES customers(id)
          ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE penjualan_detail (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        penjualan_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        price INTEGER NOT NULL CHECK(price >= 0),
        qty INTEGER NOT NULL CHECK(qty > 0),
        discount INTEGER NOT NULL DEFAULT 0 CHECK(discount >= 0),
        total INTEGER NOT NULL CHECK(total >= 0),
        total_hpp INTEGER NOT NULL CHECK(total_hpp >= 0),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (penjualan_id)
          REFERENCES penjualan(id)
          ON DELETE CASCADE,
        FOREIGN KEY (product_id)
          REFERENCES produks(id)
          ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE penjualan_pembayaran (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        penjualan_id INTEGER NOT NULL,
        jumlah_bayar INTEGER NOT NULL CHECK(jumlah_bayar > 0),
        metode_bayar TEXT NOT NULL DEFAULT 'tunai',
        tanggal_bayar TEXT NOT NULL,
        keterangan TEXT,
        bukti_pembayaran TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (penjualan_id)
          REFERENCES penjualan(id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE produksi (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nomor_produksi TEXT NOT NULL UNIQUE,
        tanggal TEXT NOT NULL,
        catatan TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE stock_movements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL,
        jenis TEXT NOT NULL
          CHECK(jenis IN ('masuk', 'keluar', 'penyesuaian')),
        qty INTEGER NOT NULL CHECK(qty > 0),
        reference_type TEXT NOT NULL
          CHECK(reference_type IN (
            'produksi', 'penjualan', 'manual', 'pembatalan'
          )),
        reference_id INTEGER,
        catatan TEXT,
        tanggal TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (product_id)
          REFERENCES produks(id)
          ON DELETE RESTRICT
      )
    ''');

    // Index untuk mempercepat pencarian.
    await db.execute('''
      CREATE INDEX idx_produk_nama
      ON produks(nama_produk)
    ''');

    await db.execute('''
      CREATE INDEX idx_produk_barcode
      ON produks(barcode)
    ''');

    await db.execute('''
      CREATE INDEX idx_penjualan_invoice
      ON penjualan(invoice)
    ''');

    await db.execute('''
      CREATE INDEX idx_penjualan_tanggal
      ON penjualan(date)
    ''');

    await db.execute('''
      CREATE INDEX idx_detail_penjualan
      ON penjualan_detail(penjualan_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_pembayaran_penjualan
      ON penjualan_pembayaran(penjualan_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_stock_product
      ON stock_movements(product_id, tanggal)
    ''');

    // Kategori awal.
    await db.insert('categories', {
      'nama_kategori': 'Kue',
      'created_at': now,
      'updated_at': now,
    });

    await db.insert('categories', {
      'nama_kategori': 'Roti',
      'created_at': now,
      'updated_at': now,
    });

    await db.insert('categories', {
      'nama_kategori': 'Minuman',
      'created_at': now,
      'updated_at': now,
    });

    await db.insert('categories', {
      'nama_kategori': 'Lainnya',
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 3) {
      await db.execute('''
        ALTER TABLE produks
        ADD COLUMN gambar_produk TEXT
      ''');
    }

    if (oldVersion < 4) {
      await db.execute('''
        ALTER TABLE penjualan_pembayaran
        ADD COLUMN bukti_pembayaran TEXT
      ''');
    }

    if (oldVersion < 5) {
      await db.execute('''
        CREATE TABLE bank_accounts (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          bank_name TEXT NOT NULL,
          account_name TEXT NOT NULL,
          account_number TEXT NOT NULL,
          is_active INTEGER NOT NULL DEFAULT 1
            CHECK(is_active IN (0, 1)),
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
    }

    if (oldVersion < 6) {
      await db.execute('''
        ALTER TABLE penjualan
        ADD COLUMN invoice_text TEXT
      ''');
    }

    if (oldVersion < 7) {
      final columns = await db.rawQuery(
        'PRAGMA table_info(penjualan)',
      );

      final columnNames = columns
          .map((column) => column['name'].toString())
          .toSet();

      if (!columnNames.contains('dp_percentage')) {
        await db.execute('''
          ALTER TABLE penjualan
          ADD COLUMN dp_percentage REAL NOT NULL DEFAULT 0
        ''');
      }

      if (!columnNames.contains('dp_amount')) {
        await db.execute('''
          ALTER TABLE penjualan
          ADD COLUMN dp_amount INTEGER NOT NULL DEFAULT 0
        ''');
      }
    }
  }

  Future<void> close() async {
    final db = _database;
    _database = null;

    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
