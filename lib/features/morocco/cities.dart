/// Moroccan cities for prayer times (no GPS needed: the user picks one).
class MoroccoCity {
  const MoroccoCity(this.id, this.ar, this.latin, this.lat, this.lng);
  final String id;
  final String ar;
  final String latin;
  final double lat;
  final double lng;
}

const moroccoCities = <MoroccoCity>[
  MoroccoCity('casablanca', 'الدار البيضاء', 'Casablanca', 33.5731, -7.5898),
  MoroccoCity('rabat', 'الرباط', 'Rabat', 34.0209, -6.8416),
  MoroccoCity('sale', 'سلا', 'Salé', 34.0531, -6.7985),
  MoroccoCity('fes', 'فاس', 'Fès', 34.0181, -5.0078),
  MoroccoCity('marrakech', 'مراكش', 'Marrakech', 31.6295, -7.9811),
  MoroccoCity('tanger', 'طنجة', 'Tanger', 35.7595, -5.8340),
  MoroccoCity('agadir', 'أكادير', 'Agadir', 30.4278, -9.5981),
  MoroccoCity('meknes', 'مكناس', 'Meknès', 33.8935, -5.5473),
  MoroccoCity('oujda', 'وجدة', 'Oujda', 34.6814, -1.9086),
  MoroccoCity('kenitra', 'القنيطرة', 'Kénitra', 34.2610, -6.5802),
  MoroccoCity('tetouan', 'تطوان', 'Tétouan', 35.5889, -5.3626),
  MoroccoCity('eljadida', 'الجديدة', 'El Jadida', 33.2316, -8.5007),
  MoroccoCity('safi', 'آسفي', 'Safi', 32.2994, -9.2372),
  MoroccoCity('mohammedia', 'المحمدية', 'Mohammedia', 33.6866, -7.3830),
  MoroccoCity('beni_mellal', 'بني ملال', 'Béni Mellal', 32.3373, -6.3498),
  MoroccoCity('nador', 'الناظور', 'Nador', 35.1681, -2.9335),
  MoroccoCity('khouribga', 'خريبكة', 'Khouribga', 32.8811, -6.9063),
  MoroccoCity('settat', 'سطات', 'Settat', 33.0010, -7.6166),
  MoroccoCity('taza', 'تازة', 'Taza', 34.2100, -4.0100),
  MoroccoCity('essaouira', 'الصويرة', 'Essaouira', 31.5085, -9.7595),
  MoroccoCity('errachidia', 'الراشيدية', 'Errachidia', 31.9314, -4.4247),
  MoroccoCity('ouarzazate', 'ورزازات', 'Ouarzazate', 30.9189, -6.8934),
  MoroccoCity('laayoune', 'العيون', 'Laâyoune', 27.1253, -13.1625),
  MoroccoCity('dakhla', 'الداخلة', 'Dakhla', 23.6848, -15.9580),
];

MoroccoCity cityById(String id) => moroccoCities.firstWhere(
  (c) => c.id == id,
  orElse: () => moroccoCities.first,
);
