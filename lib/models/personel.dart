class Personel {
  final String nama;
  final String pangkat;
  final String nrp;
  final String kesatuan;
  final String satker;
  final String tmtAwal;
  final String sprin;
  final String tempat;
  final String tlpn;
  final String senpi;
  final String simsa;
  final String masaBerlakuSimsa;
  final String ketSprin;
  final String kategori;

  Personel({
    required this.nama,
    required this.pangkat,
    required this.nrp,
    required this.kesatuan,
    required this.satker,
    required this.tmtAwal,
    required this.sprin,
    required this.tempat,
    required this.tlpn,
    required this.senpi,
    required this.simsa,
    required this.masaBerlakuSimsa,
    required this.ketSprin,
    required this.kategori,
  });

  Map<String, dynamic> toJson() {
    return {
      'nama': nama,
      'pangkat': pangkat,
      'nrp': nrp,
      'kesatuan': kesatuan,
      'satker': satker,
      'tmtAwal': tmtAwal,
      'sprin': sprin,
      'tempat': tempat,
      'tlpn': tlpn,
      'senpi': senpi,
      'simsa': simsa,
      'masaBerlakuSimsa': masaBerlakuSimsa,
      'ketSprin': ketSprin,
      'kategori': kategori,
    };
  }

  factory Personel.fromJson(Map<String, dynamic> json) {
    return Personel(
      nama: json['nama'] ?? '',
      pangkat: json['pangkat'] ?? '',
      nrp: json['nrp'] ?? '',
      kesatuan: json['kesatuan'] ?? '',
      satker: json['satker'] ?? '',
      tmtAwal: json['tmtAwal'] ?? '',
      sprin: json['sprin'] ?? '',
      tempat: json['tempat'] ?? '',
      tlpn: json['tlpn'] ?? '',
      senpi: json['senpi'] ?? '',
      simsa: json['simsa'] ?? '',
      masaBerlakuSimsa: json['masaBerlakuSimsa'] ?? '',
      ketSprin: json['ketSprin'] ?? '',
      kategori: json['kategori'] ?? '',
    );
  }
}

class RekapBaris {
  final String lokasi;
  final int mako;
  final int yonA;
  final int yonB;
  final int yonC;
  final int yonD;
  final int total;

  RekapBaris({
    required this.lokasi,
    required this.mako,
    required this.yonA,
    required this.yonB,
    required this.yonC,
    required this.yonD,
    required this.total,
  });
}