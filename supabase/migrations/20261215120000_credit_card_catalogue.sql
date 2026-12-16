-- Credit card catalogue: issuers with the logo the app shows, and card names
-- with face artwork. Read-only reference data for everyone; no client writes.
-- Keep the card rows in step with assets/catalogue/credit_cards.json.

create table public.credit_card_issuers (
  bank_name text primary key check (length(btrim(bank_name)) > 0),
  issuer_name text not null,
  logo_url text check (logo_url is null or logo_url like 'https://%'),
  updated_at timestamptz not null default now()
);

create table public.credit_card_catalogue (
  id bigint generated always as identity primary key,
  bank_name text not null references public.credit_card_issuers (bank_name) on update cascade,
  card_name text not null check (length(btrim(card_name)) > 0),
  artwork_url text check (artwork_url is null or artwork_url like 'https://%'),
  updated_at timestamptz not null default now(),
  unique (bank_name, card_name)
);

alter table public.credit_card_issuers enable row level security;
alter table public.credit_card_catalogue enable row level security;

revoke all on public.credit_card_issuers, public.credit_card_catalogue from anon, authenticated;
grant select on public.credit_card_issuers, public.credit_card_catalogue to anon, authenticated;

create policy "Anyone can read card issuers" on public.credit_card_issuers
  for select to anon, authenticated using (true);
create policy "Anyone can read the card catalogue" on public.credit_card_catalogue
  for select to anon, authenticated using (true);

-- Banks shown with initials have no logo_url: their only sources are wide
-- wordmarks, tiny favicons or nothing at all.
insert into public.credit_card_issuers (bank_name, issuer_name, logo_url) values
  ('HDFC Bank', 'HDFC Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/hdfc/symbol.svg'),
  ('State Bank of India', 'State Bank of India (SBI Card)', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/sbin/symbol.svg'),
  ('ICICI Bank', 'ICICI Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/icic/symbol.svg'),
  ('Axis Bank', 'Axis Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/utib/symbol.svg'),
  ('IDFC FIRST Bank', 'IDFC FIRST Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/idfb/symbol.svg'),
  ('Kotak Mahindra Bank', 'Kotak Mahindra Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/kkbk/symbol.svg'),
  ('RBL Bank', 'RBL Bank', null),
  ('Bank of Baroda', 'Bank of Baroda (BOBCARD Ltd)', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/barb/symbol.svg'),
  ('YES Bank', 'YES Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/yesb/symbol.svg'),
  ('IndusInd Bank', 'IndusInd Bank', 'https://www.google.com/s2/favicons?domain=indusind.com&sz=128'),
  ('Federal Bank', 'Federal Bank', null),
  ('Canara Bank', 'Canara Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/cnrb/symbol.svg'),
  ('American Express', 'American Express', 'https://www.americanexpress.com/apple-touch-icon.png'),
  ('AU Small Finance Bank', 'AU Small Finance Bank', 'https://www.google.com/s2/favicons?domain=aubank.in&sz=128'),
  ('Punjab National Bank', 'Punjab National Bank (PNB)', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/punb/symbol.svg'),
  ('HSBC', 'HSBC India', 'https://www.google.com/s2/favicons?domain=hsbc.co.in&sz=128'),
  ('SBM Bank India', 'SBM Bank India', null),
  ('North East Small Finance Bank', 'slice Small Finance Bank', null),
  ('Standard Chartered', 'Standard Chartered Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/scbl/symbol.svg'),
  ('Union Bank of India', 'Union Bank of India', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/ubin/symbol.svg'),
  ('Unity Small Finance Bank', 'Unity Small Finance Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/unba/symbol.svg'),
  ('Utkarsh Small Finance Bank', 'Utkarsh Small Finance Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/utks/symbol.svg'),
  ('South Indian Bank', 'South Indian Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/sibl/symbol.svg'),
  ('Citibank', 'Citibank (Residual Portfolio)', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/citi/symbol.svg'),
  ('DBS Bank India', 'DBS Bank India', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/dbss/symbol.svg'),
  ('Indian Bank', 'Indian Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/idib/symbol.svg'),
  ('Indian Overseas Bank', 'Indian Overseas Bank (IOB)', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/ioba/symbol.svg'),
  ('Jammu & Kashmir Bank', 'Jammu & Kashmir Bank (J&K Bank)', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/jaka/symbol.svg'),
  ('CSB Bank', 'CSB Bank', null),
  ('Bank of India', 'Bank of India', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/bkid/symbol.svg'),
  ('City Union Bank', 'City Union Bank', 'https://www.google.com/s2/favicons?domain=cityunionbank.com&sz=128'),
  ('Suryoday Small Finance Bank', 'Suryoday Small Finance Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/sury/symbol.svg'),
  ('IDBI Bank', 'IDBI Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/ibkl/symbol.svg'),
  ('DCB Bank', 'DCB Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/dcbl/symbol.svg'),
  ('Bandhan Bank', 'Bandhan Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/bdbl/symbol.svg'),
  ('Equitas Small Finance Bank', 'Equitas Small Finance Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/esfb/symbol.svg'),
  ('Tamilnad Mercantile Bank', 'Tamilnad Mercantile Bank (TMB)', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/tmbl/symbol.svg'),
  ('Dhanlaxmi Bank', 'Dhanlaxmi Bank', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/dlxb/symbol.svg'),
  ('Karur Vysya Bank', 'Karur Vysya Bank (KVB)', 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/kvbl/symbol.svg'),
  ('ESAF Small Finance Bank', 'ESAF Small Finance Bank', null),
  ('Saraswat Co-operative Bank', 'Saraswat Co-operative Bank', null)
on conflict (bank_name) do update
  set issuer_name = excluded.issuer_name, logo_url = excluded.logo_url, updated_at = now();

insert into public.credit_card_catalogue (bank_name, card_name, artwork_url) values
  ('American Express', 'American Express Platinum Reserve', 'https://www.americanexpress.com/content/dam/amex/in/benefits/reserve-new-card-art/bold_reserve_in_480x304.gif'),
  ('American Express', 'American Express Platinum Travel', 'https://www.americanexpress.com/content/dam/amex/in/benefits/Plat_Travel_New_Card_Art.png'),
  ('American Express', 'American Express SmartEarn', 'https://www.americanexpress.com/content/dam/amex/in/homepage_new/cards/smart_earn.png'),
  ('Axis Bank', 'Magnus Credit Card', 'https://www.axis.bank.in/images/default-source/magnus/webp/card-front-lg.webp?sfvrsn=a0996d41_1'),
  ('Axis Bank', 'Neo Credit Card', 'https://www.axis.bank.in/images/default-source/creditcard/webp/neo.webp?sfvrsn=51d35b85_2'),
  ('HDFC Bank', 'Diners Club Black Credit Card', 'https://s7ap1.scene7.com/is/image/hdfcbankPWS/diners-club-black?fmt=webp-alpha'),
  ('HDFC Bank', 'Freedom Credit Card', 'https://s7ap1.scene7.com/is/image/hdfcbankPWS/freedom-credit-card?fmt=webp-alpha'),
  ('HDFC Bank', 'IRCTC HDFC Bank Credit Card', 'https://s7ap1.scene7.com/is/image/hdfcbankPWS/Card-Facia-IRCTC?fmt=webp-alpha'),
  ('HDFC Bank', 'Marriott Bonvoy HDFC Bank Credit Card', 'https://s7ap1.scene7.com/is/image/hdfcbankPWS/Card-Facia-Marriott-Bonvoy?fmt=webp-alpha'),
  ('HDFC Bank', 'Millennia Credit Card', 'https://www.hdfc.bank.in/content/dam/hdfcbankpws/in/en/personal-banking/calculators/millennia-credit-card-savings-calculator/millennia_Card_Facia.png'),
  ('HDFC Bank', 'MoneyBack Credit Card', 'https://s7ap1.scene7.com/is/image/hdfcbankPWS/moneyback-credit-card?fmt=webp-alpha'),
  ('HDFC Bank', 'Regalia Credit Card', 'https://s7ap1.scene7.com/is/image/hdfcbankPWS/regalia-credit-card?fmt=webp-alpha'),
  ('HDFC Bank', 'Regalia Gold Credit Card', 'https://s7ap1.scene7.com/is/image/hdfcbankPWS/regalia-gold-credit-card?fmt=png-alpha'),
  ('HDFC Bank', 'Swiggy HDFC Bank Credit Card', 'https://s7ap1.scene7.com/is/image/hdfcbankPWS/card-facia-swiggy?fmt=webp-alpha'),
  ('HDFC Bank', 'Tata Neu Plus HDFC Bank Credit Card', 'https://s7ap1.scene7.com/is/image/hdfcbankPWS/tata-neu-p?fmt=webp-alpha&cropN=0.302,0,0.396,1&rotate=270'),
  ('ICICI Bank', 'Adani One ICICI Bank Signature', 'https://www.icici.bank.in/content/dam/icicibank-revamp/images/cards/adani-one/adani-one-signature-desktop.webp'),
  ('ICICI Bank', 'Amazon Pay ICICI Bank Credit Card', 'https://www.icici.bank.in/content/dam/icicibank/india/managed-assets/revamp-page-images/cards/amazon/amazon-card-banner.webp'),
  ('ICICI Bank', 'Chennai Super Kings ICICI Bank Credit Card', 'https://www.icici.bank.in/content/dam/icicibank/india/managed-assets/revamp-page-images/credit-card/csk/csk-desktop.webp'),
  ('ICICI Bank', 'Emirates Skywards ICICI Bank Emeralde Credit Card', 'https://www.icici.bank.in/content/dam/icicibank/india/managed-assets/revamp-page-images/credit-card/emirates-emeralde.webp'),
  ('ICICI Bank', 'Emirates Skywards ICICI Bank Rubyx', 'https://www.icici.bank.in/content/dam/icicibank/india/managed-assets/revamp-page-images/cards/emeralde-rubyx/emirates-rubyx-crad-d.webp'),
  ('ICICI Bank', 'Emirates Skywards ICICI Bank Sapphiro', 'https://www.icici.bank.in/content/dam/icicibank/india/managed-assets/revamp-page-images/cards/sapphiro-credit-card/sapphiro-desktop.webp'),
  ('ICICI Bank', 'ICICI Bank Coral RuPay Credit Card', 'https://www.icici.bank.in/content/dam/icicibank-revamp/credit-card/pdp/coral.webp'),
  ('ICICI Bank', 'ICICI Bank Expressions', 'https://www.icici.bank.in/content/dam/icicibank-revamp/credit-card/desktop/expressions-desk.webp'),
  ('ICICI Bank', 'ICICI Bank HPCL Coral', 'https://www.icici.bank.in/content/dam/icicibank-revamp/images/cards/hpcl-coral/coral-desktop.webp'),
  ('ICICI Bank', 'ICICI Bank HPCL Super Saver', 'https://www.icici.bank.in/content/dam/icicibank-revamp/credit-card/desktop/hpcl-supersaver.webp'),
  ('ICICI Bank', 'ICICI Bank Parakram', 'https://www.icici.bank.in/content/dam/icicibank-revamp/credit-card/desktop/parakram.webp'),
  ('ICICI Bank', 'ICICI Bank Parakram Select', 'https://www.icici.bank.in/content/dam/icicibank-revamp/credit-card/desktop/parakram-select.webp'),
  ('ICICI Bank', 'ICICI Bank Platinum Chip', 'https://www.icici.bank.in/content/dam/icicibank/india/managed-assets/revamp-page-images/credit-card/platinum-chip/platinum-desktop.webp'),
  ('ICICI Bank', 'MakeMyTrip ICICI Bank Platinum', 'https://www.icici.bank.in/content/dam/icicibank/india/managed-assets/revamp-page-images/cards/makemytrip/mmt-platinum-d.webp'),
  ('ICICI Bank', 'MakeMyTrip ICICI Bank Signature', 'https://www.icici.bank.in/content/dam/icicibank/india/managed-assets/revamp-page-images/cards/makemytrip/mmt-signature-d.webp'),
  ('IDFC FIRST Bank', 'First Business', 'https://www.idfcfirstbank.com/content/dam/idfcfirstbank/images/cc-landing-nobs/BUSINESS-Credit-Card-2X.webp'),
  ('IDFC FIRST Bank', 'FIRST WOW! Credit Card', 'https://www.idfcfirstbank.com/content/dam/idfcfirstbank/images/cc-landing-nobs/WOW-2x-credit-card-image-updated.webp'),
  ('IDFC FIRST Bank', 'IDFC FIRST Mayura', 'https://www.idfcfirstbank.com/content/dam/idfcfirstbank/images/cc-landing-nobs/MAYURA-2x-credit-card-image-updated.webp'),
  ('IDFC FIRST Bank', 'IDFC FIRST Millennia', 'https://www.idfcfirstbank.com/content/dam/idfcfirstbank/images/cc-landing-nobs/MILLENNIA-2x-credit-card-image-updated.webp'),
  ('IDFC FIRST Bank', 'IDFC FIRST Power Plus', 'https://www.idfcfirstbank.com/content/dam/idfcfirstbank/images/cc-landing-nobs/POWER-Plus-2x-credit-card-image-updated.webp'),
  ('IDFC FIRST Bank', 'IDFC FIRST Select', 'https://www.idfcfirstbank.com/content/dam/idfcfirstbank/images/cc-landing-nobs/SELECT-2x-credit-card-image-updated.webp'),
  ('IDFC FIRST Bank', 'IDFC FIRST Wealth', 'https://www.idfcfirstbank.com/content/dam/idfcfirstbank/images/cc-landing-nobs/WEALTH-2x-credit-card-image-updated.webp'),
  ('Kotak Mahindra Bank', 'Kotak Air', 'https://www.kotak.bank.in/content/dam/Kotak/herosliderbanner/kotak-air-credit-card-new-d.jpg.transform/transformer-width-380-height-107/image.jpg'),
  ('Kotak Mahindra Bank', 'Kotak Air+ Prime', 'https://www.kotak.bank.in/content/dam/Kotak/herosliderbanner/kotak-air-plus-prime-credit-card-d.jpg.transform/transformer-width-380-height-107/image.jpg'),
  ('Kotak Mahindra Bank', 'Kotak Cashback+ Prime', 'https://www.kotak.bank.in/content/dam/Kotak/herosliderbanner/kotak-cashback-plus-prime-credit-card-d.jpg.transform/transformer-width-380-height-107/image.jpg'),
  ('Kotak Mahindra Bank', 'Kotak Privy League Signature', 'https://www.kotak.bank.in/content/dam/Kotak/Product-Card-Images-Mobile/privy-league-signature-credit-card.jpg'),
  ('Kotak Mahindra Bank', 'Kotak Royale Signature', 'https://www.kotak.bank.in/content/dam/Kotak/Product-Card-Images-Mobile/royale-signature-credit-card.jpg'),
  ('Kotak Mahindra Bank', 'Kotak White Reserve', 'https://www.kotak.bank.in/content/dam/Kotak/herosliderbanner/White-Reserve-Card_360x216.jpg'),
  ('Kotak Mahindra Bank', 'PVR Gold', 'https://www.kotak.bank.in/content/dam/Kotak/herosliderbanner/pvr-gold-cc-h.jpg'),
  ('Kotak Mahindra Bank', 'PVR Platinum', 'https://www.kotak.bank.in/content/dam/Kotak/Product-Card-Images-Mobile/pvr-platinum-product-mobile.jpg'),
  ('Standard Chartered', 'Standard Chartered Digismart', 'https://www.sc.com/content/dam/sc/in/credit-cards/digismart-credit-card-tile.jpg'),
  ('Standard Chartered', 'Standard Chartered Rewards', 'https://www.sc.com/content/dam/sc/in/credit-cards/in-rewards-card-pintile.jpg'),
  ('Standard Chartered', 'Standard Chartered Super Value Titanium', 'https://www.sc.com/content/dam/sc/in/credit-cards/my-svt-pintile.jpg'),
  ('Standard Chartered', 'Standard Chartered Ultimate', 'https://www.sc.com/content/dam/sc/in/credit-cards/Ultimate-card-Banner-400-x-400-v1.jpg'),
  ('State Bank of India', 'SimplySAVE SBI Card', 'https://www.sbicard.com/static-resources/img/card/card-face-assets/for-website/front/vertical/simply-save-card-face-min.png'),
  ('State Bank of India', 'Tata Neu Infinity SBI Card', 'https://www.sbicard.com/static-resources/img/card/card-face-assets/for-website/front/vertical/tata-neu-infinity-card-face-min.png')
on conflict (bank_name, card_name) do update
  set artwork_url = excluded.artwork_url, updated_at = now();
