/// A word from old Moroccan daily life ("kelmat lyoum"): what it is and how
/// it is used. MIMO teaches one a day.
class Kelma {
  const Kelma(
    this.word,
    this.latin,
    this.meaningAr,
    this.meaningLatin,
    this.en,
  );
  final String word;
  final String latin;
  final String meaningAr;
  final String meaningLatin;
  final String en;
}

const kelmat = <Kelma>[
  Kelma(
    'الكانون',
    'L-kanoun',
    'موقد صغير ديال الطين كيشعلو فيه الفاخر، كيطيبو عليه الطاجين وأتاي.',
    'Mew9ed sghir d tin kich3lo fih lfakher, kitaybo 3lih tajine w atay.',
    'A small clay charcoal stove for tajine and tea.',
  ),
  Kelma(
    'الخابية',
    'L-khabya',
    'جرة كبيرة ديال الطين، كانو كيخبيو فيها الزيت ولا الما ولا الخليع.',
    'Jarra kbira d tin, kano kikhbbiw fiha zzit wla lma wla lkhli3.',
    'A big clay jar for oil, water or khlii.',
  ),
  Kelma(
    'الطيفور',
    'Ttayfour',
    'طبلة صغيرة مدورة وواطية، كانت العائلة كتجمع عليها باش تاكل.',
    'Tabla sghira mdowra w watya, kant l3a2ila katjme3 3liha bach takol.',
    'A low round table the family ate around.',
  ),
  Kelma(
    'الحايك',
    'L-7ayk',
    'إزار طويل أبيض، كانت العيالات كيتغطاو بيه ملي كيخرجو.',
    'Izar twil byed, kant l3yalat kitghttaw bih mlli kikhrjo.',
    'A long white veil-cloth women wrapped themselves in.',
  ),
  Kelma(
    'البلغة',
    'L-belgha',
    'صباط تقليدي ديال الجلد بلا كعب، كيتلبس مع الجلابة.',
    'Sbbat ta9lidi d jjeld bla k3eb, kitlbes m3a jjellaba.',
    'Traditional leather slippers worn with a djellaba.',
  ),
  Kelma(
    'القصعة',
    'L-9es3a',
    'ماعون كبير ديال الخشب ولا الطين، كيفتلو فيه الكسكس وكياكلو فيه جماعة.',
    'Ma3oun kbir d lkhchb wla tin, kifetlo fih lkesksou w kiyaklo fih jma3a.',
    'A big wooden or clay bowl for making and sharing couscous.',
  ),
  Kelma(
    'الطراح',
    'Ttrrah',
    'الخدام ديال الفران د الحومة، كان كيدوز يجمع الخبز من الديور باش يطيبو.',
    'Lkhddam d lfrran d l7ouma, kan kidouz yjme3 lkhobz men ddiour bach ytaybo.',
    'The neighbourhood-oven worker who collected bread from the houses.',
  ),
  Kelma(
    'الكراب',
    'L-gerrab',
    'بياع الما فالزنقة، بلباسو الحمر والشاشية والناقوس اللي كيرن.',
    'Biya3 lma f zzen9a, b lbaso l7mer w chachiya w nna9ous lli kirenn.',
    'The street water-seller with his red outfit and bell.',
  ),
  Kelma(
    'النفار',
    'Nneffar',
    'فرمضان، كان كيدور فالدروب بالنفار ديالو فالليل باش يفيق الناس للسحور.',
    'F Ramadan, kan kidour f ddroub b nnfar dyalo f lil bach yfiye9 nnas l s7our.',
    'In Ramadan he blew a long horn at night to wake people for suhoor.',
  ),
  Kelma(
    'المسيد',
    'L-msid',
    'المدرسة القرآنية الصغيرة ديال الدراري، فين كيكتبو باللوحة والصمغ.',
    'Lmadrasa l9or2aniya sghira d drari, fin kiktbo b llo7a w ssmagh.',
    'The small Quran school for children, with wooden boards.',
  ),
  Kelma(
    'الحلايقي',
    'L-7layqi',
    'الفنان ديال الحلقة، كيحكي القصص ولا كيضحك الناس، بحال فساحة جامع الفنا.',
    'Lfennan d l7al9a, ki7ki l9issas wla kid77ek nnas, b7al f sa7at Jama3 lfna.',
    'The storyteller-performer of the street circle, like in Jemaa el-Fna.',
  ),
  Kelma(
    'السقاية',
    'Ssa99aya',
    'نافورة ديال الما فالحومة، مزوقة بالزليج، كيشربو منها الناس وكيعمرو.',
    'Nafoura d lma f l7ouma, mzow9a b zzlij, kichrbo mnha nnas w ki3mmro.',
    'The public zellige fountain of the neighbourhood.',
  ),
  Kelma(
    'الصمعة',
    'Ssem3a',
    'الصومعة ديال الجامع، الطويلة اللي كيطلع منها الأذان.',
    'Ssawm3a d jjame3, ttwila lli kitla3 mnha l2adan.',
    'The minaret of the mosque.',
  ),
  Kelma(
    'الهجهوج',
    'L-hejhouj',
    'آلة ديال كناوة بثلاثة ديال الوتار، صوتها غليظ كيدخل للقلب.',
    'Ala d gnawa b tlata d lwtar, sowtha ghlid kidkhol l l9elb.',
    'The three-string Gnawa bass lute (guembri).',
  ),
  Kelma(
    'القراقب',
    'L-9ra9eb',
    'صنوج ديال الحديد كيضربو بيهم كناوة فاليدين، تشاق تشاق تشاق!',
    'Snouj d l7did kidrbo bihom gnawa f lidin, tchaq tchaq tchaq!',
    'The iron castanets of the Gnawa.',
  ),
  Kelma(
    'السلهام',
    'Sselham',
    'كبوط طويل بالقب ديال الصوف ولا الملف، كيتلبس فوق الجلابة فالبرد.',
    'Kbbout twil b l9ob d ssouf wla lmelf, kitlbes fou9 jjellaba f lberd.',
    'A long hooded wool cape worn over the djellaba.',
  ),
  Kelma(
    'الشربيل',
    'Ccherbil',
    'صباط ديال العيالات مطرز بالصقلي، كيتلبس فالأعراس.',
    'Sbbat d l3yalat mtarrez b sse9li, kitlbes f l2a3ras.',
    'Embroidered women\'s slippers for weddings.',
  ),
  Kelma(
    'المضمة',
    'L-medma',
    'السمطة ديال الذهب ولا الفضة اللي كتلبسها العروسة مع القفطان.',
    'Ssemta d dheb wla lfedda lli katlbsha l3rousa m3a l9eftan.',
    'The gold or silver belt worn with the caftan.',
  ),
  Kelma(
    'الفنار',
    'L-fnar',
    'ضو ديال زمان بالشمعة ولا الزيت، كيتحمل فاليد فالليل.',
    'Dow d zman b chm3a wla zzit, kit7mel f lyedd f lil.',
    'An old hand lantern with a candle or oil.',
  ),
  Kelma(
    'الحصيرة',
    'L-7sira',
    'فراش منسوج بالسمار، كيتفرش فالأرض ولا فالجامع.',
    'Frach mensouj b ssmmar, kitferrech f l2ard wla f jjame3.',
    'A woven rush mat for the floor or the mosque.',
  ),
  Kelma(
    'الدراز',
    'Dderraz',
    'الصانع اللي كينسج الحوايج والزرابي فالمرمة ديال الخشب.',
    'Ssane3 lli kinsej l7wayj w zzrabi f lmerma d lkhchb.',
    'The weaver at his wooden loom.',
  ),
  Kelma(
    'البراد',
    'L-berrad',
    'الإبريق ديال أتاي، ديال النقرة ولا الإينوكس، اللي كيتصب منو أتاي من الفوق باش تطلع الرغوة.',
    'L-ibri9 d atay, d nne9ra wla l-inox, lli kitsebb mno atay men lfou9 bach tla3 rrghwa.',
    'The Moroccan teapot, poured from high to make foam.',
  ),
];
