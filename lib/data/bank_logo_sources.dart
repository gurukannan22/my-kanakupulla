import '../domain/finance_providers.dart';
import '../domain/gold_plan_jewellers.dart';
import '../domain/tracked_services.dart';

/// IFSC prefixes used by the pinned Indian Banks logo collection, by bank slug.
const bankLogoCodes = <String, String>{
  'state-bank-of-india': 'sbin',
  'bank-of-baroda': 'barb',
  'bank-of-india': 'bkid',
  'bank-of-maharashtra': 'mahb',
  'canara-bank': 'cnrb',
  'central-bank-of-india': 'cbin',
  'indian-bank': 'idib',
  'indian-overseas-bank': 'ioba',
  'punjab-and-sind-bank': 'psib',
  'punjab-national-bank': 'punb',
  'uco-bank': 'ucba',
  'union-bank-of-india': 'ubin',
  'axis-bank': 'utib',
  'bandhan-bank': 'bdbl',
  'city-union-bank': 'ciub',
  'csb-bank': 'csbk',
  'dcb-bank': 'dcbl',
  'dhanlaxmi-bank': 'dlxb',
  'federal-bank': 'fdrl',
  'hdfc-bank': 'hdfc',
  'icici-bank': 'icic',
  'idbi-bank': 'ibkl',
  'idfc-first-bank': 'idfb',
  'indusind-bank': 'indb',
  'jammu-and-kashmir-bank': 'jaka',
  'karnataka-bank': 'karb',
  'karur-vysya-bank': 'kvbl',
  'kotak-mahindra-bank': 'kkbk',
  'nainital-bank': 'ntbl',
  'rbl-bank': 'ratn',
  'south-indian-bank': 'sibl',
  'tamilnad-mercantile-bank': 'tmbl',
  'yes-bank': 'yesb',
  'au-small-finance-bank': 'aubl',
  'capital-small-finance-bank': 'clbl',
  'equitas-small-finance-bank': 'esfb',
  'esaf-small-finance-bank': 'esmf',
  'jana-small-finance-bank': 'jsfb',
  'north-east-small-finance-bank': 'nesf',
  'shivalik-small-finance-bank': 'smcb',
  'suryoday-small-finance-bank': 'sury',
  'ujjivan-small-finance-bank': 'ujvn',
  'unity-small-finance-bank': 'unba',
  'utkarsh-small-finance-bank': 'utks',
  'airtel-payments-bank': 'airp',
  'fino-payments-bank': 'fino',
  'india-post-payments-bank': 'ipos',
  'jio-payments-bank': 'jiop',
  'paytm-payments-bank': 'pytm',
  'citibank': 'citi',
  'dbs-bank-india': 'dbss',
  'deutsche-bank': 'deut',
  'hsbc': 'hsbc',
  'standard-chartered': 'scbl',
};

/// Symbols that render blank, incorrectly coloured, or fail to decode in Flutter.
/// Banks in [bankLogoUrls] use those icons instead.
const bankLogoUnusableSymbols = <String>{
  'csb-bank',
  'esaf-small-finance-bank',
  'federal-bank',
  'nainital-bank',
  'rbl-bank',
};

/// Site or publisher app icons for banks whose pinned symbol is unusable or missing. PNG or JPEG; see docs/bank-logos.md for sources.
const bankLogoUrls = <String, String>{
  'american-express': 'https://www.americanexpress.com/apple-touch-icon.png',
  'au-small-finance-bank': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/f7/31/05/f731056b-832c-89a6-8cec-eb96f3f367fd/AppIcon-0-0-1x_U007emarketing-0-6-0-sRGB-85-220.png/180x180bb.jpg',
  'city-union-bank': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/e3/2b/51/e32b51a7-971d-a657-9202-a9c7ba367c67/AppIcon-0-0-1x_U007emarketing-0-7-0-sRGB-85-220.png/180x180bb.jpg',
  'csb-bank': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/0a/ec/d6/0aecd6b7-1e08-10f5-1329-8f7444a43f67/AppIcon-0-0-1x_U007emarketing-0-7-0-0-0-85-220.png/180x180bb.jpg',
  'esaf-small-finance-bank': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/16/aa/d5/16aad50d-2679-00dd-47f2-01b35eb63cd9/AppIcon-0-0-1x_U007epad-0-9-0-85-220.png/180x180bb.jpg',
  'federal-bank': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/19/a4/b1/19a4b122-6fe5-d8f5-d2ad-e23615a75540/AppIcon-0-0-1x_U007emarketing-0-8-0-0-GLES2_U002c0-85-220.png/180x180bb.jpg',
  'hsbc': 'https://www.hsbc.co.in/etc.clientlibs/dpws/clientlibs-public/clientlib-site/resources/favicons/apple-touch-icon.png',
  'indusind-bank': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/29/53/7b/29537b95-a904-d3dc-ba07-e35d27e06adf/AppIcon-1x_U007emarketing-0-11-0-85-220-0.png/180x180bb.jpg',
  'nainital-bank': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/5c/9b/ef/5c9befd0-5442-3079-5662-37f37b4b3e4a/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/180x180bb.jpg',
  'rbl-bank': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/19/3e/f4/193ef461-064b-627d-39a8-f80888ad92c1/AppIcon-0-0-1x_U007emarketing-0-7-0-sRGB-85-220.png/180x180bb.jpg',
};

/// Size-checked site icons and publisher artwork for provider badges.
const providerLogoUrlsByDomain = <String, String>{
  'adityabirlacapital.com':
      'https://www.adityabirlacapital.com/apple-touch-icon.png',
  'amazon.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/78/2c/c9/782cc9e7-3a6f-13bc-4525-ada44233ecf3/AppIcon-0-0-1x_U007epad-0-1-0-0-85-220.png/180x180bb.jpg',
  'augmont.com': 'https://www.augmont.com/assets/logos/apple-touch-icon.png',
  'avrswarnamahal.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/a7/d3/dd/a7d3dd06-e2a7-888c-84b7-5e2db6f658c8/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/256x256bb.jpg',
  'bajajfinserv.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/1f/85/2c/1f852c23-f029-7572-35db-5de5b959a232/AppIcon-0-1x_U007emarketing-0-11-0-85-220-0.png/180x180bb.jpg',
  'bajajhousingfinance.in': 'https://www.bajajhousingfinance.in/documents/37350/13113820/favicon/c503a26b-ae00-cd64-f325-a8c00ce71ff9',
  'bharatpe.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/eb/5a/65/eb5a659b-0088-654e-6fb2-af6d671eae58/AppIcon-0-0-1x_U007ephone-0-1-0-85-220.png/180x180bb.jpg',
  'bhimagold.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/5d/4e/99/5d4e998e-ecb6-bc4c-c1c3-c87ace82725d/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/256x256bb.jpg',
  'bluestone.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/03/d4/ae/03d4ae2b-fd63-f355-1193-ae42718da394/AppIcon-production-0-0-1x_U007emarketing-0-8-0-85-220.png/256x256bb.jpg',
  'caratlane.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/30/12/72/3012721c-13ce-5efa-5a16-e4f90a227a47/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/256x256bb.jpg',
  'cashe.co.in': 'https://www.cashe.co.in/wp-content/uploads/2023/12/cropped-favicon_cashe-192x192.png',
  'cholamandalam.com':
      'https://www.cholamandalam.com/apple-touch-icon-144x144.png',
  'cred.club': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/b3/54/ab/b354ab9b-57bd-4ea1-b1ec-41c5a0441683/AppIcon-0-0-1x_U007emarketing-0-11-0-sRGB-85-220.png/180x180bb.jpg',
  'creditsaison.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/a5/b7/f2/a5b7f252-5c3d-2a87-6eca-79bf1733d25f/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/180x180bb.jpg',
  'digigold.com': 'https://www.digigold.com/media/original/public/site/ZwMB0gkSw8OwmyJd5PXXff9QsHu67FagwdiEqukY.png',
  'fello.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/02/33/ba/0233ba9e-299f-f2ea-38bb-9b2e6d4f7a25/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/180x180bb.jpg',
  'fiydaa.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/0b/90/d3/0b90d318-37ee-59b1-b004-cee6ca281c1d/AppIcon-0-0-1x_U007ephone-0-11-0-85-220.png/180x180bb.jpg',
  'flexiloans.com':
      'https://www.flexiloans.com/_astro/apple-touch-icon.B2kQmGZb.png',
  'freo.money': 'https://play-lh.googleusercontent.com/fgbFJXBfkl93274oiGOuZumiZ4mUVG5eowpt6UbFa1ASpURD1bGToHZ6sT3N2E152ZiecXYPAn9o9C7H9N79RA=s180',
  'groww.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/fc/11/8a/fc118a23-5516-e621-edcf-26cf61eb16ab/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/180x180bb.jpg',
  'grtjewels.com': 'https://play-lh.googleusercontent.com/gVxooswoJl-YdT7LkXydmSJGPk5dHJEgKU_iQXhBJet_uESrbV4EhB0944fupqOJ9GOHHpNAfE003FxjTzj10A=s256',
  'gullak.money': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/a5/74/29/a5742935-531a-4794-74ba-75fcdef79267/AppIcon-0-0-1x_U007emarketing-0-7-0-85-220.png/180x180bb.jpg',
  'hdbfs.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/98/8f/31/988f315c-a13e-1754-af32-7f26dde5e253/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/180x180bb.jpg',
  'herofincorp.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/04/e9/2d/04e92d92-c827-a91a-862d-b78eb11fd808/AppIcon-0-0-1x_U007emarketing-0-6-0-85-220.png/180x180bb.jpg',
  'homecredit.co.in': 'https://play-lh.googleusercontent.com/ptaUdyCdh7qvyie6CCGjAWzeJe1njvBWoecUDTRShj_L35c8mgHfjQxQEWhMWsDKG7d44rp_brGyo40im6L3=s180',
  'homefirstindia.com': 'https://play-lh.googleusercontent.com/9Xi556mh9wB9m8XNN9Sck0oyawcPv4WA5FuyU5oYhvKUL4UETAoub7PEpUMHfoQmCwAbedgPr11qXC0bmNlYtw=s180',
  'iifl.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/ea/14/51/ea1451bc-d55b-3222-97c3-0bf0280bdc6e/AppIcon-1x_U007emarketing-0-6-0-85-220-0.png/180x180bb.jpg',
  'incred.com': 'https://www.incred.com/icons/icon-192x192.png?v=fbfa2d46ff4e31f565932f0aca4be9f6',
  'jiofinance.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/fc/ee/76/fcee763f-5dba-0898-31be-814c8f663c14/AppIcon-0-0-1x_U007emarketing-0-6-0-85-220.png/180x180bb.jpg',
  'josalukkas.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/c6/fc/b9/c6fcb9f2-bb12-fb5f-4179-93ee77032bae/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/256x256bb.jpg',
  'joyalukkas.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/91/98/ff/9198ff2d-f964-abf0-229b-ff34cdad28ea/AppIcon-0-0-1x_U007epad-0-11-0-85-220.png/256x256bb.jpg',
  'jupiter.money':
      'https://jupiter.money/content/images/size/w256h256/2021/07/Frame-10.png',
  'kalyanjewellers.net': 'https://www.kalyanjewellers.net/images/logo-icon.svg',
  'khazanajewellery.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/09/0b/f3/090bf384-7594-6473-ee75-de0d3667bc2f/appicon-0-0-1x_U007emarketing-0-8-0-85-220.png/256x256bb.jpg',
  'kirtilals.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple112/v4/86/9f/9b/869f9b95-2325-0adf-4b5b-c5cdcf737a84/AppIcon-0-0-1x_U007emarketing-0-0-0-10-0-0-sRGB-0-0-0-GLES2_U002c0-512MB-85-220-0-0.png/256x256bb.jpg',
  'kissht.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/21/9d/1c/219d1c07-35f3-5469-7672-ac7c3e8984e7/AppIcon-0-0-1x_U007emarketing-0-6-0-85-220.png/180x180bb.jpg',
  'kreditbee.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/3d/b6/3d/3db63d27-9b85-9adb-49d4-4692be912e6c/AppIcon-0-0-1x_U007emarketing-0-8-0-sRGB-85-220.png/180x180bb.jpg',
  'lalithaajewellery.com':
      'https://www.lalithaajewellery.com/favicon_io/apple-touch-icon.png',
  'lendingkart.com': 'https://media.lendingkart.com/wp-content/uploads/2021/03/cropped-Group-13-192x192.png',
  'lichousing.com':
      'https://www.lichousing.com/images/apple-touch-icon-152x152.png',
  'loantap.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/e5/69/84/e5698456-791d-2bc2-e867-ad0f8d2e9525/AppIcon-0-0-1x_U007emarketing-0-6-0-85-220.png/180x180bb.jpg',
  'ltfs.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/ef/f6/67/eff6674a-29f5-d214-f01f-b7d5be3f7751/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/180x180bb.jpg',
  'mahindrafinance.com': 'https://play-lh.googleusercontent.com/1UkU-12LJYdH4HnGGGGH8FHVVugR8yExi42fChMsLzMG_Uz7tsgIy3SdzR-lWnYymLLduLVm2JcbAepdRuRu=s180',
  'malabargoldanddiamonds.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/dd/79/28/dd79286f-0337-8fea-c394-0963e55aa5c6/AppIcon-1x_U007ephone-0-11-0-85-220-0.png/256x256bb.jpg',
  'manappuram.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/74/f7/78/74f7781d-8390-a091-a11b-0d72bdb4e9ca/AppIcon-0-0-1x_U007emarketing-0-6-0-85-220.png/180x180bb.jpg',
  'moneyview.in': 'https://www.moneyview.in/favicon/apple-icon-180x180.png',
  'muthootfinance.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/46/8d/8b/468d8b73-1b89-4736-87ba-f9d28d49c233/AppIcon-0-0-1x_U007emarketing-0-8-0-sRGB-85-220.png/180x180bb.jpg',
  'muthootfincorp.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/04/b3/61/04b36121-60aa-2c82-c276-101afde8c2f4/AppIcon-0-0-1x_U007ephone-0-1-0-sRGB-85-220.png/180x180bb.jpg',
  'myjar.app': 'https://www.myjar.app/wp-content/uploads/2025/08/jar_logo_512_2-1-150x150.png',
  'nacjewellers.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/8d/9f/cd/8d9fcd9b-0f9d-6ae4-e40e-6645a601656e/AppIcon-0-0-1x_U007epad-0-1-85-220.png/256x256bb.jpg',
  'navi.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/db/39/6e/db396ee5-6032-23ec-29b7-34a8aca3c2c1/AppIcon-0-0-1x_U007ephone-0-1-0-85-220.png/180x180bb.jpg',
  'pay.google.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/83/42/2b/83422b98-3e75-83d3-2f25-82e9511f444b/GPayAppIcon-0-0-1x_U007ephone-0-0-0-1-0-0-0-85-220.png/180x180bb.jpg',
  'paytm.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/b4/a5/d0/b4a5d0a8-aaa0-da43-e8bf-13c5dd23c090/AppIcon-0-0-1x_U007ephone-0-1-0-85-220.png/180x180bb.jpg',
  'pcjeweller.com': 'https://www.pcjeweller.com/img/home/pcjPicks.svg',
  'phonepe.com': 'https://www.phonepe.com/webstatic/15908/icons/icon-192x192.png?v=1e5c98f168b1aeec4e1d02c0739fa229',
  'pnbhousing.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple112/v4/8c/0f/af/8c0faffb-35ba-4760-6d56-d282be3b0ed3/AppIcon-0-0-1x_U007emarketing-0-0-0-7-0-0-sRGB-0-0-0-GLES2_U002c0-512MB-85-220-0-0.png/180x180bb.jpg',
  'pngjewellers.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/44/43/43/4443436b-d19f-7086-1966-4840a2598e40/AppIcon-0-0-1x_U007epad-0-1-0-85-220.png/256x256bb.jpg',
  'poonawallafincorp.com':
      'https://poonawallafincorp.com/o/pfl-theme/images/favicon.png',
  'pothysswarnamahal.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/aa/26/e4/aa26e415-8423-1ea4-8bf7-41a1221a94e0/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/256x256bb.jpg',
  'princejewellery.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/1b/19/3d/1b193d47-55ac-7d85-95b6-7fcb75f7ec65/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/256x256bb.jpg',
  'safegold.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/26/f1/65/26f16507-5eb2-d63a-274b-9ee3279b9821/AppIcon-0-0-1x_U007emarketing-0-6-0-85-220.png/180x180bb.jpg',
  'saravanaelite.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/ef/90/ea/ef90ea30-9df2-e188-cb48-c1ea55300764/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/256x256bb.jpg',
  'saravanaonline.com': 'https://play-lh.googleusercontent.com/rzi-uIt-yBMIAtIA2WPa4Dzs1Sh1dCb64iMdn0hFsPi9f0vuPzBZqvP972-3uOfqfZlcFHS6p9C61Vp8y11PdQ=s256',
  'saravanastoreslegend.co.in': 'https://play-lh.googleusercontent.com/mHtEJLK2CDoMjXbx2HyKtSz5VEIbWSYhHwb8XXN1AJL-pzbPHcpTf5Z2fc-K7calDOmeTFVvdY_5ET7ar59I=s256',
  'sencogoldanddiamonds.com': 'https://play-lh.googleusercontent.com/o9RT_CJBx44Y8bkHeVBLgR2-JR0ogiglD0npA-gzKrnsjEkeflbONUaJjnm1JD0n5aq0D3GRY-_ThPufX5rgNlc=s256',
  'shriramfinance.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/28/b4/03/28b40381-7938-07d3-73fe-5d5d5f2f3fc2/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/180x180bb.jpg',
  'sktm.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/80/88/05/808805da-181e-d9c6-e9ce-42c197ac7170/AppIcon-0-0-1x_U007epad-0-1-85-220.png/256x256bb.jpg',
  'smfgindiacredit.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/ca/04/7f/ca047f30-43cb-f32f-0c30-a1e303968a28/AppIcon-0-0-1x_U007emarketing-0-6-0-85-220.png/180x180bb.jpg',
  'stoex.in': 'https://play-lh.googleusercontent.com/pcsb/AEecpha1-4yfqnyVvx2DCEAsvyyxeLU5OObe6RxwY47LTvxjs7hE1asHFwmZ4CyZBcb9kthRMuskpLiquFFhdf4AR-Q1GbxXzbM=s180',
  'sundaramfinance.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/1d/fb/01/1dfb01c2-9721-4e1c-9f35-695d79d94f1a/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/180x180bb.jpg',
  'tanishq.co.in': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/12/03/f7/1203f7c2-b10c-dd36-46b0-26cf0cc94b59/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/256x256bb.jpg',
  'tatacapital.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/73/84/23/738423d7-eea0-d9ee-9c98-c20aae697a81/AppIcon-0-0-1x_U007emarketing-0-7-0-85-220.png/180x180bb.jpg',
  'tbzoriginal.com': 'https://upload.wikimedia.org/wikipedia/en/b/b1/Tribhovandas_Bhimji_Zaveri.svg',
  'tbztheoriginal.com': 'https://upload.wikimedia.org/wikipedia/en/b/b1/Tribhovandas_Bhimji_Zaveri.svg',
  'thangamayil.com': 'https://play-lh.googleusercontent.com/LBjl53LD7JpWKpZwm16q_t6O9LMBaMlzp1GfSSHd3SrfzxG67ea6SX9Bh0h6QUVzt0Wmt76Dp4ib5cpe4oLZZA=s256',
  'tvscredit.com': 'https://play-lh.googleusercontent.com/1Mp5SS0bUytNWVhy7PU3rjllUsZWQM-28S5oG0615QFjiQZcK-mGJr_ltmDfxzwmqpX4g8cIH5zBWClM0EtAbw=s180',
  'vummidi.com': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/5a/23/be/5a23be3b-d4f5-b9ce-304a-bd4375bb4595/AppIcon-0-0-1x_U007emarketing-0-11-0-85-220.png/256x256bb.jpg',
};

final _jewellerLogos = {
  for (final jeweller in goldPlanJewellers)
    providerKey(jeweller.name):
        providerLogoUrlsByDomain[Uri.parse(jeweller.logoUrl)
            .queryParameters['domain']] ??
        jeweller.logoUrl,
};

String? financeProviderLogoUrl(String slug) =>
    switch (financeProviderDomains[slug]) {
      final domain? => providerLogoUrlsByDomain[domain] ?? siteIconUrl(domain),
      null => _jewellerLogos[slug] ?? sharedProviderLogoUrls[slug],
    };

/// A site's icon, used for providers known only by their website.
String siteIconUrl(String domain) =>
    'https://www.google.com/s2/favicons?domain=$domain&sz=128';

/// Logos of providers people added for everyone, by slug; filled when the
/// shared list loads. The cache checks type and size like any other logo.
final sharedProviderLogoUrls = <String, String>{};

/// Records where [provider]'s logo comes from: its own link, else its site.
void rememberSharedProviderLogo(SharedProvider provider) {
  final slug = providerKey(provider.name);
  if (financeProviderDomains.containsKey(slug)) return;
  final url = switch ((provider.logoUrl, provider.website)) {
    (final logo?, _) when logo.startsWith('https://') => logo,
    (_, final site?) => siteIconUrl(site),
    _ => null,
  };
  if (url != null) sharedProviderLogoUrls.putIfAbsent(slug, () => url);
}

const tamilNaduGramaBankSlug = 'tamil-nadu-grama-bank';
const tamilNaduGramaBankLogo =
    'https://tngb.bank.in/public/img/logo/tngb_new_logo.svg';

const coBrandLogoPrefix = 'cobrand:';

const paymentNetworkLogoPrefix = 'network:';

const _paymentLogos =
    'https://cdn.jsdelivr.net/gh/datatrans/payment-logos@b4175c7/assets/cards';

/// Card network and UPI marks, keyed by `paymentNetworkKey`. A `-alt` key is
/// the version on the brand colour, used in dark mode. The card marks are
/// CC BY-SA 4.0 from datatrans/payment-logos; see docs/bank-logos.md.
const paymentNetworkLogoUrls = <String, String>{
  'visa': '$_paymentLogos/visa.svg',
  'visa-alt': '$_paymentLogos/visa-alt.svg',
  'mastercard': '$_paymentLogos/mastercard.svg',
  'mastercard-alt': '$_paymentLogos/mastercard-alt.svg',
  'rupay': '$_paymentLogos/rupay.svg',
  'rupay-alt': '$_paymentLogos/rupay-alt.svg',
  'maestro': '$_paymentLogos/maestro.svg',
  'maestro-alt': '$_paymentLogos/maestro-alt.svg',
  'amex': '$_paymentLogos/american-express.svg',
  'diners': '$_paymentLogos/diners.svg',
  'jcb': '$_paymentLogos/jcb.svg',
  'discover': '$_paymentLogos/discover.svg',
  'unionpay': '$_paymentLogos/unionpay.svg',
  'upi':
      'https://upload.wikimedia.org/wikipedia/commons/e/e1/UPI-Logo-vector.svg',
  'upi-alt': 'https://upload.wikimedia.org/wikipedia/commons/6/6f/UPI_logo.svg',
};

/// Square brand icons for co-branded credit cards, keyed by co-brand slug.
const coBrandLogoUrls = <String, String>{
  'amazon-pay': 'https://pbs.twimg.com/profile_images/1214220012979920898/N4tFtfjN_400x400.png',
  'flipkart': 'https://play-lh.googleusercontent.com/mlWjVjxflQoYJHBBgDQ08FqT8i3KnDG__2RH8P-GWOKlEPAIo8TllTZo3HDQ3J5zlO6oAhc1FAv0Bf2on0wL8w=s128',
  'swiggy': 'https://play-lh.googleusercontent.com/FJ5W5ygiN-DYfpd2-3LqyN5F-OxDtQ7z_9v5nAeD4vOrN8kQitoOwULactKgKvktXowVEM491wE-unmGmnt8OWM=s128',
  'tata-neu': 'https://play-lh.googleusercontent.com/kTa8k1W70pv5O5IUt5PyjUa7GNp3B30mlBqDAwmhEDYbM3N0n1zDGF27EbNdXq2gt22VYX0SmtRp-SttEU_s3Q=s128',
  'airtel': 'https://play-lh.googleusercontent.com/v00UJ-fq2PRJgxukJtiZY5JVGcP-uEi44zRWWIgTaB7kw6lZ8KOxpqTsIQe-MLcS_ojUT3XXY-XfoiCUL1J9lg=s128',
  'zomato': 'https://play-lh.googleusercontent.com/F3A40FhcqC9fAoPeYpC_olDg2Upkq1UsylJCvmZmB7a26R0S6L-2Zo35-exR8n-__0M-uFTHq3T_nbS9oxDQ15w=s128',
  'makemytrip': 'https://play-lh.googleusercontent.com/_dXIQDuR0zm2GVbcPla3IQMTmCIh-6bDKNZ1jELwTn82BWrkmte-EZDKiAJ7qigppAyYqUEf8Zf74cvVKzjKZA=s128',
  'ixigo': 'https://play-lh.googleusercontent.com/Om9HkuMOAkzstkIMLZzoIbn6RtfYGzPAdlhvduh_R0Jn-PK2m-eFuQ1Kb82OeP9QEvVM_lgaioEtFUgvc262kQ=s128',
  'myntra': 'https://play-lh.googleusercontent.com/G4PzdZ4rHsX_itOqEa603UMdUmCcEgA4uvmuGJ4mSRkA8zJ8UkPGSGYptSK0yM9mmx6WlJCKEASy8WxXE8XBHg=s128',
  'irctc': 'https://play-lh.googleusercontent.com/zwiNMuB10nmp3HTXdM9gNoAZBAQOur4AvXr-JMr9PPmsYtqxPGGGp-RJnKC14WVcnPWjhMpmb876okDltLDD0g=s128',
  'bpcl': 'https://play-lh.googleusercontent.com/7vgoLszGOVhv9orn3YfMBEu_1cHSkqrc80PNuBrlz66U4jVcKnTOQ_LEOeH-p3SOkyEWkHUDbEoe-pRAiYKB7w=s128',
  'indianoil': 'https://play-lh.googleusercontent.com/kdXs1UTwbDd-PSBDvXrJ7KfTZdL-6iiY98PaLy3RYv2AmI8lk4bx71ACz9QKPD9ynwNyPg-AA35LSl_p0gvoOg=s128',
  'phonepe': 'https://play-lh.googleusercontent.com/ARGoCZk-5QCKPpyTsGhn1WahhPbVMa95T1U7clwnI8gjtW-YNY96rAANqFkuENbU35IbYF2Gjg2UjZXA495x0A=s128',
  'paytm': 'https://play-lh.googleusercontent.com/WDGsMRuVENnZPEpV4DEaXw12qtMY3em85xpmZqcXzeh0iT_eXFtAU9VUj-Z7xNQQd5DMqrkKSs9D0qbI1rlt=s128',
  'pixel': 'https://play-lh.googleusercontent.com/qWEBpiz-BWq2_KecSbw9kX9tg53Whpc9wLRbVf63EU3L16uZFstxGdUVj6goibO-08-3dU32HzK2Qz9Mf4o8ig=s128',
};

/// Only upgraded sources bypass the old disk entry on first use.
final upgradedLogoSlugs = {
  'au-small-finance-bank',
  'city-union-bank',
  'csb-bank',
  'esaf-small-finance-bank',
  'federal-bank',
  'hsbc',
  'indusind-bank',
  'nainital-bank',
  'rbl-bank',
  for (final entry in financeProviderDomains.entries)
    if (providerLogoUrlsByDomain.containsKey(entry.value)) entry.key,
  for (final j in goldPlanJewellers)
    if (_jewellerLogos[providerKey(j.name)] != j.logoUrl) providerKey(j.name),
};

final _jewellerSlugs = {for (final j in goldPlanJewellers) providerKey(j.name)};

/// Disk cache key for [slug]; upgraded jeweller icons use `hd2:` so older
/// cached entries (or missed favicons) refresh on next display.
String logoStoreKey(String slug) {
  if (_jewellerSlugs.contains(slug)) return 'hd2:$slug';
  return upgradedLogoSlugs.contains(slug) ? 'hd1:$slug' : slug;
}

/// Publisher app icons for tracked services, by service key. A service that is
/// not here uses its site's icon.
const serviceLogoUrls = <String, String>{
  'adobe-acrobat': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/9d/8d/6b/9d8d6ba6-f370-de26-ea09-5faa796f8523/ReleaseAppIcon-0-0-1x_U007emarketing-0-8-0-sRGB-85-220.png/180x180bb.jpg',
  'airtel-recharge': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/1c/90/a9/1c90a967-6dc8-23ff-a38e-bcd03e8e583d/AppIcon-0-0-1x_U007ephone-0-1-0-85-220.png/180x180bb.jpg',
  'amazon-prime': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/72/40/2a/72402a2e-2d1c-3fdc-8df0-cf763901294a/AppIcon-0-0-1x_U007epad-0-1-0-0-85-220.png/180x180bb.jpg',
  'apple-music': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/ef/cf/1e/efcf1ef2-c20a-0363-c9eb-4f1de6bad7ec/musicValkyrie-0-0-1x_U007epad-0-1-0-85-220.png/180x180bb.jpg',
  'apple-tv': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/a2/74/61/a274610a-1537-0429-df1b-afacfad5a478/tvCalistoga-0-0-1x_U007epad-0-1-0-sRGB-85-220.png/180x180bb.jpg',
  'audible': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/bd/a9/97/bda997d5-5805-21dd-7023-946bdcbfc7bf/AppIcon-0-0-1x_U007emarketing-0-0-0-8-0-0-0-85-220.png/180x180bb.jpg',
  'canva': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/a2/0e/67/a20e67d1-f489-26da-9adf-dc6aafae93df/AppIcon-0-0-1x_U007epad-0-11-0-85-220.png/180x180bb.jpg',
  'chatgpt': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/79/d5/73/79d57389-3bdc-2667-60a5-bdbfe128f6a5/AppIcon-0-0-1x_U007epad-0-0-0-1-0-0-85-220.png/180x180bb.jpg',
  'claude': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/7e/d9/86/7ed986b9-62b5-3bb9-46ab-ad8729af801b/AppIcon-0-0-1x_U007epad-0-0-0-1-0-0-85-220.png/180x180bb.jpg',
  'crunchyroll': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/8c/1a/2c/8c1a2c0c-e2d3-b1f4-125d-9130f284825c/AppIcon-0-0-1x_U007epad-0-1-0-85-220.png/180x180bb.jpg',
  'dropbox': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/e1/9d/6d/e19d6d33-1136-9099-83b5-671a270a9bf2/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/180x180bb.jpg',
  'gemini': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/6b/0f/0c/6b0f0cc0-8996-e680-a9f7-f6dc48ff9f4a/AppIcon-0-0-1x_U007epad-0-0-0-1-0-0-0-0-85-220.png/180x180bb.jpg',
  'github': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/d3/8f/75/d38f75d4-f768-5449-ac01-1578f6ee7c54/AppIcon-0-0-1x_U007epad-0-1-85-220.png/180x180bb.jpg',
  'google-one': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/45/06/53/45065320-559d-85df-0ca4-855168e98fc4/logo_one_color-0-0-1x_U007emarketing-0-0-0-7-0-0-0-0-85-220.png/180x180bb.jpg',
  'jio-recharge': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/f3/80/6c/f3806c00-f72e-21a1-7b7d-42d9ed11bd2d/AppIcon-0-0-1x_U007emarketing-0-6-0-85-220.png/180x180bb.jpg',
  'jiohotstar': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/ef/3d/a9/ef3da9f1-30ff-ef8c-5d5b-4e417ced0c6d/AppIcon-IN-0-0-1x_U007epad-0-1-0-85-220.png/180x180bb.jpg',
  'linkedin-premium': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/8d/8e/e7/8d8ee7e0-5de7-7991-77c6-d1cd93c919f1/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/180x180bb.jpg',
  'netflix': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/e0/ae/ba/e0aebafc-ce8d-c03a-24e2-4170b869db28/AppIcon-0-0-1x_U007epad-0-1-0-sRGB-0-85-220.png/180x180bb.jpg',
  'notion': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/07/76/b9/0776b948-de2f-a297-6382-c6f48362e57d/AppIconProd-0-0-1x_U007epad-0-0-0-1-0-0-85-220.png/180x180bb.jpg',
  'sonyliv': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/11/1d/5d/111d5d32-39bb-6b44-2037-a0b2cc34c076/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/180x180bb.jpg',
  'spotify': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/b6/7e/e9/b67ee97c-2d08-5e8d-b010-730e05436421/AppIcon-0-0-1x_U007epad-0-1-0-0-85-220.png/180x180bb.jpg',
  'sun-nxt': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/ee/75/b7/ee75b769-4749-db75-ff49-9fb2b2526e97/AppIcon-0-0-1x_U007emarketing-0-11-0-sRGB-85-220.png/180x180bb.jpg',
  'swiggy-one': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/e0/38/5b/e0385b91-7f91-75f5-a391-e92da2d187d0/AppIcon-0-0-1x_U007epad-0-1-0-85-220.png/180x180bb.jpg',
  'tata-play': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/c6/64/95/c664959e-6521-889f-95d6-bc46f7dbb199/AppIcon-0-0-1x_U007emarketing-0-8-0-85-220.png/180x180bb.jpg',
  'youtube-music': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/94/06/7f/94067f8a-66ba-d58a-607b-9a7deb1e5532/logo_youtube_music_2024_q4_color-0-0-1x_U007emarketing-0-0-0-7-0-0-0-85-220.png/180x180bb.jpg',
  'youtube-premium': 'https://is1-ssl.mzstatic.com/image/thumb/Purple221/v4/cf/ba/d3/cfbad38b-4063-8c53-7905-955799cb51fa/logo_youtube_2024_q4_color-0-0-1x_U007emarketing-0-0-0-7-0-0-0-85-220.png/180x180bb.jpg',
  'zee5': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/5b/ac/8e/5bac8eb7-7003-ce10-6a88-be3edca1bd9d/AppIcon-0-0-1x_U007emarketing-0-11-0-0-85-220.png/180x180bb.jpg',
  'zomato-gold': 'https://is1-ssl.mzstatic.com/image/thumb/Purple211/v4/5a/f7/39/5af739b7-dca6-b663-9c2d-8fd0af45d44e/AppIcon-0-0-1x_U007ephone-0-1-0-85-220.png/180x180bb.jpg',
};

/// Prefixes of [BankLogoSource] slugs for subscriptions: a known service, and
/// a link the owner typed.
const serviceLogoPrefix = 'service:';
const linkLogoPrefix = 'link:';

/// Every service that has a logo. They are fetched together, so the logo host
/// cannot tell which ones the owner pays for.
final serviceLogoSlugs = [
  for (final s in trackedServices)
    if (s.isBrand) '$serviceLogoPrefix${s.key}',
];

String? trackedLogoUrl(String slug) {
  if (slug.startsWith(serviceLogoPrefix)) {
    final key = slug.substring(serviceLogoPrefix.length);
    final service = serviceByKey(key);
    if (service == null || !service.isBrand) return null;
    return serviceLogoUrls[key] ?? siteIconUrl(service.domain);
  }
  if (!slug.startsWith(linkLogoPrefix)) return null;
  final link = parseLogoLink(slug.substring(linkLogoPrefix.length));
  if (link == null) return null;
  final uri = Uri.parse(link);
  return uri.path.isEmpty ? siteIconUrl(uri.host) : link;
}
