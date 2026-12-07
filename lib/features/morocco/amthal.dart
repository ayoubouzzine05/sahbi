/// A Moroccan proverb (mtel) and what it means, in Darija.
class Mtel {
  const Mtel(this.ar, this.latin, this.meaningAr, this.meaningLatin, this.en);
  final String ar;
  final String latin;
  final String meaningAr;
  final String meaningLatin;
  final String en;
}

/// Well-known Moroccan proverbs only (never invented ones).
const amthal = <Mtel>[
  Mtel(
    'اللي فاتك بليلة، فاتك بحيلة',
    'Lli fatek b lila, fatek b 7ila',
    'اللي كبر منك ولو بشوية، عندو تجربة كثر منك، سمع ليه.',
    'Lli kber mnek wakha b chwiya, 3ando tajriba ktar mnek, sme3 lih.',
    'Whoever is a night older than you is a trick wiser.',
  ),
  Mtel(
    'قطرة قطرة كيحمل الواد',
    '9tra 9tra kay7mel lwad',
    'الحاجة الكبيرة كتجي بالشوية بالشوية، بحال الفلوس اللي كتجمعها درهم درهم.',
    'L7aja lkbira katji b chwiya b chwiya, b7al lflous lli katjme3ha dirham dirham.',
    'Drop by drop the river floods: small steps make big things.',
  ),
  Mtel(
    'اللي بغا العسل يصبر لقريص النحل',
    'Lli bgha l3sel yesber l9ris n7el',
    'اللي بغا شي حاجة زوينة خصو يصبر على التعب ديالها.',
    'Lli bgha chi 7aja zwina khasso yesber 3la t3ab dyalha.',
    'Who wants honey must bear the bee stings.',
  ),
  Mtel(
    'الكلمة الزينة كتخرج الحنش من غارو',
    'Lkelma zzina katkhrrej l7nech men gharo',
    'الهضرة الحلوة كتحل كاع الأبواب، حتى مع الناس الصعيبين.',
    'L-hedra l7lwa kat7ell ga3 lbiban, 7ta m3a nnas s3ibin.',
    'A kind word brings the snake out of its hole.',
  ),
  Mtel(
    'اللي تلف يشد الأرض',
    'Lli tlef ychedd l2ard',
    'إلا تلفتي وما عرفتيش آش دير، وقف، تهدن، وفكر قبل ما تزيد.',
    'Ila tlefti w ma 3reftich ach dir, w9ef, thedden w fekker 9bel ma tzid.',
    'If you are lost, stop and stand still.',
  ),
  Mtel(
    'سبع صنايع والرزق ضايع',
    'Seb3 sna2e3 w rrez9 daye3',
    'اللي كيبدل الخدمة كل نهار، كيعرف بزاف ديال الحوايج ولكن ما كيربح والو. ركز على وحدة.',
    'Lli kibeddel lkhedma kol nhar, ki3ref bzaf d l7wayej walakin ma kirbe7 walou. Rekkez 3la we7da.',
    'Seven trades and still no living: focus on one.',
  ),
  Mtel(
    'اللي بغا يربح، العام طويل',
    'Lli bgha yerbe7, l3am twil',
    'ما تزربش، الوقت باقي، والنجاح كيبغي الصبر.',
    'Ma tzrbch, lwe9t ba9i, w nnaja7 kibghi sbar.',
    'Who wants to win has the whole year: no rush.',
  ),
  Mtel(
    'ما يحس بالجمرة غير اللي كواتو',
    'Ma y7ess b jjamra ghir lli kwato',
    'غير اللي داز من شي مشكل كيفهم الوجع ديالو مزيان.',
    'Ghir lli daz men chi mochkil kifhem lwje3 dyalo mzyan.',
    'Only the one it burned feels the ember.',
  ),
  Mtel(
    'عيش نهار، تسمع خبار',
    '3ich nhar, tsme3 khbar',
    'كل نهار كيجيب الجديد ديالو، الدنيا فيها العجب.',
    'Kol nhar kijib jdid dyalo, ddonya fiha l3jeb.',
    'Live a day, hear news: every day brings surprises.',
  ),
  Mtel(
    'كبرها تصغار',
    'Kebberha tsghar',
    'ما تعطيش للمشكل كثر من القيمة ديالو، تهنى وغادي يصغار.',
    'Ma t3tich l lmochkil ktar men l9ima dyalo, thenna w ghadi ysghar.',
    'Make it big and it gets small: don\'t worry too much.',
  ),
  Mtel(
    'يد وحدة ما كتصفقش',
    'Yedd we7da ma katsaffe9ch',
    'بوحدك ما تقدرش، مع الناس كتنجح. التعاون هو السر.',
    'B wa7dek ma t9derch, m3a nnas katnje7. Tta3awon howa sser.',
    'One hand can\'t clap: teamwork.',
  ),
  Mtel(
    'المزوق من برا، آش خبارك من الداخل',
    'Lmzowe9 men barra, ach khbarek men ddakhel',
    'ما تغترش بالشكل، المهم هو اللي لداخل.',
    'Ma tghterrch b chkel, lmohim howa lli l dakhel.',
    'Decorated outside, how are you inside? Looks deceive.',
  ),
  Mtel(
    'اللي عضو الحنش، كيخاف من الحبل',
    'Lli 3eddo l7nech, kikhaf men l7bel',
    'اللي تضر مرة، كيولي حاضي راسو بزاف.',
    'Lli tdarr merra, kiwelli 7adi raso bzaf.',
    'Bitten by a snake, scared of a rope.',
  ),
  Mtel(
    'الجار قبل الدار',
    'Jjar 9bel ddar',
    'قبل ما تشري ولا تكري، شوف الجيران، حيت هوما اللي غادي تعيش معاهم.',
    'Gbel ma tchri wla tkri, chouf jiran, 7it homa lli ghadi t3ich m3ahom.',
    'The neighbour before the house.',
  ),
  Mtel(
    'دير الخير وانساه',
    'Dir lkhir w nsah',
    'عاون الناس وما تبقاش تحسب ولا تمن عليهم.',
    '3awen nnas w ma tb9ach t7seb wla tmenn 3lihom.',
    'Do good and forget it.',
  ),
  Mtel(
    'خوك خوك، لا يغرك صاحبك',
    'Khouk khouk, la ighorrek sa7bek',
    'العائلة هي اللي كتبقى معاك فالوقت الصعيب.',
    'L3a2ila hiya lli katb9a m3ak f lwe9t s3ib.',
    'Your brother is your brother: family first.',
  ),
  Mtel(
    'باب النجار مخلوع',
    'Bab nnjjar mekhlou3',
    'كتلقى الصانع كيعاون الناس كاملين ونسا راسو.',
    'Kat l9a ssane3 ki3awen nnas kamlin w nsa raso.',
    'The carpenter\'s door is broken.',
  ),
  Mtel(
    'الطمع كيفسد الطبع',
    'Ttma3 kifsed ttab3',
    'اللي ما كيقنعش، الطمع كيبدل الأخلاق ديالو.',
    'Lli ma ki9ne3ch, ttma3 kibeddel lakhla9 dyalo.',
    'Greed spoils character.',
  ),
  Mtel(
    'ما قدو فيل، زادوه فيلة',
    'Ma 9eddo fil, zadouh fila',
    'كان عندو مشكل واحد كبير، وزادو عليه واحد آخر.',
    'Kan 3ando mochkil wa7ed kbir, w zadou 3lih wa7ed akhor.',
    'An elephant was too much, so they added another.',
  ),
  Mtel(
    'الصبر مفتاح الفرج',
    'Sber meftah lfaraj',
    'صبر شوية، والأمور غادي تتحل إن شاء الله.',
    'Sber chwiya, w lomour ghadi tt7ell inchallah.',
    'Patience is the key to relief.',
  ),
];
