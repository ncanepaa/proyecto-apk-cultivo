-- 0008: catálogos regionales de bancos y variedades con procedencia.
-- Se incluyen solo asociaciones banco/variedad respaldadas por fichas públicas.
-- El catálogo es para identificar plantas, no certifica legalidad, inventario ni disponibilidad.
alter table public.seed_bank_catalog
  add column if not exists origin_country text,
  add column if not exists source_url text;
insert into public.seed_bank_catalog (name,origin_country,source_url,status)
values
  ('1439','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Chita','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Goyo Finders Genetics','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Green Lion Seeds','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Heaven''s Fruit','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Kame Seeds','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('La Maga','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Mountain Seeds','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Pachamama','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Pot Corn','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Riqui Genetics','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Satan&Co','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Shuga','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Silver River Seeds','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Sweed Lab','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('The Barrio','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Trendon Genetics','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Yeruti Seeds','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Lechugas Genetics','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Billy Seeds','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('SE+','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('Colección MDS','Argentina','https://mercadodesemillas.com/bancos','approved'),
  ('BSF Seeds','Chile','https://www.bsfseeds.cl/','approved'),
  ('Seeds Chile','Chile','https://www.seedschile.cl/','approved'),
  ('ClonIn Uruguay','Uruguay','https://www.clonin.uy/','approved'),
  ('ACE Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Barney''s Farm','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Blimburn Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Bodhi Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Buddha Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Cannarado Genetics','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Compound Genetics','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('DNA Genetics','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Dutch Passion','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Elev8 Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Ethos Genetics','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Exotic Genetix','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Fast Buds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Gage Green Genetics','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Green House Seed Co.','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Greenpoint Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Growers Choice','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Humboldt Seed Company','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Humboldt Seed Organization','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('In House Genetics','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Karma Genetics','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Kannabia','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Mephisto Genetics','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Medical Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Night Owl Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Paradise Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Pyramid Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Royal Queen Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Sensi Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Sweet Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('The Kush Brothers','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('T.H.Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Black Tuna','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Pure Instinto','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Ziplock Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('R-Kiem Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Seedstockers','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Seedsman','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Nirvana Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Serious Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Soma Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('World of Seeds','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('710 Genetics','Internacional','https://searcher.cannis.org/bancos','approved'),
  ('Mr Nice Seedbank','Internacional','https://searcher.cannis.org/bancos','approved')
on conflict do nothing;
insert into public.genetics_catalog (bank,variety,sources,status)
values
  ('Silver River Seeds','Golosilver',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/golosilver','title','Catálogo público')),'approved'),
  ('Silver River Seeds','Mendo Chem',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/mendo-chem','title','Catálogo público')),'approved'),
  ('Silver River Seeds','Cuasi Frutti',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/cuasi-frutti','title','Catálogo público')),'approved'),
  ('Sweed Lab','Mac S1',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/mac-s1','title','Catálogo público')),'approved'),
  ('Sweed Lab','Tropicana WFC',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/tropicana-wfc','title','Catálogo público')),'approved'),
  ('Sweed Lab','Bad Cherry Boy',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/bad-cherry-boy','title','Catálogo público')),'approved'),
  ('Sweed Lab','Miracle Breath',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/miracle-breath','title','Catálogo público')),'approved'),
  ('Sweed Lab','Garlicquinn',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/garlicquinn','title','Catálogo público')),'approved'),
  ('Kame Seeds','Mafuba 2.0',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/','title','Catálogo público')),'approved'),
  ('Kame Seeds','Maleba',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/','title','Catálogo público')),'approved'),
  ('Kame Seeds','Kame Haze',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/kame-haze','title','Catálogo público')),'approved'),
  ('Kame Seeds','Ozaru Cheese',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/ozaru-cheese','title','Catálogo público')),'approved'),
  ('Riqui Genetics','Clericó',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/clerico','title','Catálogo público')),'approved'),
  ('Green Lion Seeds','Cremosa',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/','title','Catálogo público')),'approved'),
  ('Green Lion Seeds','Cherry Fizz',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/','title','Catálogo público')),'approved'),
  ('Green Lion Seeds','Oreoz Sour',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/','title','Catálogo público')),'approved'),
  ('1439','1439XMT Choco OG',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/','title','Catálogo público')),'approved'),
  ('BSF Seeds','Rainbows',jsonb_build_array(jsonb_build_object('url','https://www.bsfseeds.cl/','title','Catálogo público')),'approved'),
  ('BSF Seeds','Blueberry',jsonb_build_array(jsonb_build_object('url','https://www.bsfseeds.cl/','title','Catálogo público')),'approved'),
  ('BSF Seeds','Gorilla Rainbow',jsonb_build_array(jsonb_build_object('url','https://www.bsfseeds.cl/','title','Catálogo público')),'approved'),
  ('BSF Seeds','Gorilla Glue Faster',jsonb_build_array(jsonb_build_object('url','https://www.bsfseeds.cl/','title','Catálogo público')),'approved'),
  ('BSF Seeds','Gorilla Glue Auto',jsonb_build_array(jsonb_build_object('url','https://www.bsfseeds.cl/','title','Catálogo público')),'approved'),
  ('BSF Seeds','El Gaucho',jsonb_build_array(jsonb_build_object('url','https://www.bsfseeds.cl/','title','Catálogo público')),'approved'),
  ('BSF Seeds','Green Tiger',jsonb_build_array(jsonb_build_object('url','https://www.bsfseeds.cl/','title','Catálogo público')),'approved'),
  ('BSF Seeds','Critical +2',jsonb_build_array(jsonb_build_object('url','https://www.bsfseeds.cl/','title','Catálogo público')),'approved'),
  ('BSF Seeds','Moby D',jsonb_build_array(jsonb_build_object('url','https://www.bsfseeds.cl/','title','Catálogo público')),'approved'),
  ('Seeds Chile','Super Skunk',jsonb_build_array(jsonb_build_object('url','https://www.seedschile.cl/tienda/clasicos/super-skunk-f1-feminizada/','title','Catálogo público')),'approved'),
  ('Seeds Chile','Skunk #1',jsonb_build_array(jsonb_build_object('url','https://www.seedschile.cl/tienda/clasicos/skunk-1/','title','Catálogo público')),'approved'),
  ('Seeds Chile','Mexico Oaxaca',jsonb_build_array(jsonb_build_object('url','https://www.seedschile.cl/tienda/regulares/mexico-oaxaca/','title','Catálogo público')),'approved'),
  ('Seeds Chile','Kush Runtz',jsonb_build_array(jsonb_build_object('url','https://www.seedschile.cl/tienda/feminizadas/kush-runtz-6-semillas-feminizadas/','title','Catálogo público')),'approved'),
  ('Seeds Chile','Colombia IBL',jsonb_build_array(jsonb_build_object('url','https://www.seedschile.cl/tienda/regulares/colombia-ibl-regular/','title','Catálogo público')),'approved'),
  ('Seeds Chile','Colombia Candy',jsonb_build_array(jsonb_build_object('url','https://www.seedschile.cl/categoria-producto/hibridos/','title','Catálogo público')),'approved'),
  ('ClonIn Uruguay','Royal Highness (URUmed1)',jsonb_build_array(jsonb_build_object('url','https://www.clonin.uy/product-page/urumed-1-royal-highness','title','Catálogo público')),'approved'),
  ('Barney''s Farm','Runtz Muffin',jsonb_build_array(jsonb_build_object('url','https://www.barneysfarm.com/runtz-muffin-523','title','Catálogo público')),'approved'),
  ('Barney''s Farm','Mimosa x Orange Punch',jsonb_build_array(jsonb_build_object('url','https://www.barneysfarm.com/us/mimosa-x-orange-punch-weed-strain-552','title','Catálogo público')),'approved'),
  ('Barney''s Farm','Blue Gelato 41',jsonb_build_array(jsonb_build_object('url','https://www.barneysfarm.com/','title','Catálogo público')),'approved'),
  ('Barney''s Farm','Runtz',jsonb_build_array(jsonb_build_object('url','https://www.barneysfarm.com/runtz-631','title','Catálogo público')),'approved'),
  ('Barney''s Farm','Lemon Cherry Gelato',jsonb_build_array(jsonb_build_object('url','https://www.barneysfarm.com/us/high-yield-marijuana-weed-strains','title','Catálogo público')),'approved'),
  ('Barney''s Farm','Banana Runtz F1',jsonb_build_array(jsonb_build_object('url','https://www.barneysfarm.com/','title','Catálogo público')),'approved'),
  ('Barney''s Farm','Blue Dream',jsonb_build_array(jsonb_build_object('url','https://www.barneysfarm.com/us/its-all-about-the-taste','title','Catálogo público')),'approved'),
  ('Barney''s Farm','Ice Cream Cake',jsonb_build_array(jsonb_build_object('url','https://www.barneysfarm.com/us/its-all-about-the-taste','title','Catálogo público')),'approved'),
  ('Royal Queen Seeds','North Thunderfuck',jsonb_build_array(jsonb_build_object('url','https://www.royalqueenseeds.com/100-low-stock-seeds','title','Catálogo público')),'approved'),
  ('Royal Queen Seeds','Kali Dog',jsonb_build_array(jsonb_build_object('url','https://www.royalqueenseeds.com/100-low-stock-seeds','title','Catálogo público')),'approved'),
  ('Royal Queen Seeds','Royal Cheese (Fast Flowering)',jsonb_build_array(jsonb_build_object('url','https://www.royalqueenseeds.com/100-low-stock-seeds','title','Catálogo público')),'approved'),
  ('Royal Queen Seeds','Pink Gorilla',jsonb_build_array(jsonb_build_object('url','https://www.royalqueenseeds.com/100-low-stock-seeds','title','Catálogo público')),'approved'),
  ('Royal Queen Seeds','Royal Gorilla',jsonb_build_array(jsonb_build_object('url','https://www.royalqueenseeds.com/','title','Catálogo público')),'approved')
on conflict (bank,variety) do nothing;

-- Productores y bancos uruguayos adicionales; algunos son viveros o biobancos, no bancos minoristas.
insert into public.seed_bank_catalog (name,origin_country,source_url,status)
values
  ('Genetics BioBanking','Uruguay','https://www.forbesuruguay.com/negocios/vio-vacio-ley-cannabis-armo-empresa-cero-n85128','approved'),
  ('Innvita','Uruguay','https://uy.linkedin.com/company/innvitanursery','approved'),
  ('Ananda Pampa','Uruguay','https://www.uruguayxxi.gub.uy/es/catalogo-compradores/cannabis/','approved'),
  ('GrowIn Uruguay','Uruguay','https://www.growin.uy/','approved')
on conflict do nothing;

insert into public.genetics_catalog (bank,variety,sources,status)
values
  ('ClonIn Uruguay','Lemon Walker (URUlemon1)',jsonb_build_array(jsonb_build_object('url','https://www.clonin.uy/category/all-products','title','Catálogo público')),'approved'),
  ('Dutch Passion','Auto Orange Bud',jsonb_build_array(jsonb_build_object('url','https://dutch-passion.com/es/semillas-de-cannabis-de-exterior','title','Catálogo público')),'approved'),
  ('Dutch Passion','Auto Blueberry',jsonb_build_array(jsonb_build_object('url','https://dutch-passion.com/es/semillas-de-cannabis-de-exterior','title','Catálogo público')),'approved'),
  ('Dutch Passion','Auto Mazar',jsonb_build_array(jsonb_build_object('url','https://dutch-passion.com/es/semillas-de-cannabis-de-exterior','title','Catálogo público')),'approved'),
  ('Dutch Passion','Auto Ultimate',jsonb_build_array(jsonb_build_object('url','https://dutch-passion.com/es/semillas-de-cannabis-de-exterior','title','Catálogo público')),'approved'),
  ('Fast Buds','Gorilla Cookies Auto',jsonb_build_array(jsonb_build_object('url','https://2fast4buds.com/seeds/bestseller-trial-pack-auto','title','Catálogo público')),'approved'),
  ('Fast Buds','Strawberry Gorilla Auto',jsonb_build_array(jsonb_build_object('url','https://2fast4buds.com/seeds/bestseller-trial-pack-auto','title','Catálogo público')),'approved'),
  ('Fast Buds','Lemon Cherry Cookies Auto',jsonb_build_array(jsonb_build_object('url','https://2fast4buds.com/seeds/bestseller-trial-pack-auto','title','Catálogo público')),'approved'),
  ('Fast Buds','Purple Lemonade Auto',jsonb_build_array(jsonb_build_object('url','https://2fast4buds.com/es/seeds/purple-lemonade','title','Catálogo público')),'approved'),
  ('Fast Buds','Guava Auto RF3',jsonb_build_array(jsonb_build_object('url','https://2fast4buds.com/seeds/rf3-trial-pack-auto','title','Catálogo público')),'approved'),
  ('Fast Buds','Strawberry Gorilla Auto RF3',jsonb_build_array(jsonb_build_object('url','https://2fast4buds.com/seeds/rf3-trial-pack-auto','title','Catálogo público')),'approved'),
  ('Fast Buds','Purple Lemonade Auto RF3',jsonb_build_array(jsonb_build_object('url','https://2fast4buds.com/seeds/rf3-trial-pack-auto','title','Catálogo público')),'approved'),
  ('Sensi Seeds','Jack Herer',jsonb_build_array(jsonb_build_object('url','https://sensiseeds.com/es/semillas-de-cannabis/sensi-seeds','title','Catálogo público')),'approved'),
  ('Sensi Seeds','Skunk #1',jsonb_build_array(jsonb_build_object('url','https://sensiseeds.com/es/semillas-de-cannabis/sensi-seeds','title','Catálogo público')),'approved'),
  ('Sensi Seeds','Northern Lights',jsonb_build_array(jsonb_build_object('url','https://sensiseeds.com/es/ganadoras-de-copas','title','Catálogo público')),'approved'),
  ('Sensi Seeds','Northern Lights #5 x Haze',jsonb_build_array(jsonb_build_object('url','https://sensiseeds.com/es/semillas-de-cannabis/sensi-seeds','title','Catálogo público')),'approved'),
  ('Sensi Seeds','Skunk #1 Automatic',jsonb_build_array(jsonb_build_object('url','https://sensiseeds.com/es/semillas-de-cannabis/sensi-seeds','title','Catálogo público')),'approved'),
  ('Green House Seed Co.','Super Lemon Haze',jsonb_build_array(jsonb_build_object('url','https://shop.greenhouseseeds.nl/es/strains-list/','title','Catálogo público')),'approved'),
  ('Green House Seed Co.','White Widow',jsonb_build_array(jsonb_build_object('url','https://shop.greenhouseseeds.nl/es/strains-list/','title','Catálogo público')),'approved'),
  ('Green House Seed Co.','White Rhino',jsonb_build_array(jsonb_build_object('url','https://shop.greenhouseseeds.nl/es/strains-list/','title','Catálogo público')),'approved'),
  ('Green House Seed Co.','King''s Juice Auto',jsonb_build_array(jsonb_build_object('url','https://shop.greenhouseseeds.nl/es/strains-list/','title','Catálogo público')),'approved'),
  ('Green House Seed Co.','Super Lemon Haze Auto CBD',jsonb_build_array(jsonb_build_object('url','https://shop.greenhouseseeds.nl/es/strains-list/','title','Catálogo público')),'approved')
on conflict (bank,variety) do nothing;

-- Anfibio Semillas es un distribuidor; Anfibio Cultivares identifica la línea de cultivares.
insert into public.seed_bank_catalog (name,origin_country,source_url,status)
values
  ('Anfibio Semillas','Argentina','https://anfibiosemillas.com/','approved'),
  ('Anfibio Cultivares','Argentina','https://anfibiosemillas.com/product-category/bancos-semillas-cannabis/cultivares-anfibio/','approved')
on conflict do nothing;

-- Asociación puntual con evidencia de catálogo, sin inferir variedades del distribuidor.
insert into public.genetics_catalog (bank,variety,sources,status)
values
  ('Pot Corn','Roadkill Skunk',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/banco/pot-corn','title','Ficha de catálogo')),'approved'),
  ('Pot Corn','Super Lemon Skunk',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/banco/pot-corn','title','Ficha de catálogo')),'approved'),
  ('Pot Corn','Sandia x Palito de la selva',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/banco/pot-corn','title','Ficha de catálogo')),'approved'),
  ('Pot Corn','Sandia x Yeti',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/sandia-x-yeti','title','Ficha de catálogo')),'approved'),
  ('Pot Corn','Wedding Cake Yeti',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/wedding-cake-yeti','title','Ficha de catálogo')),'approved'),
  ('Heaven''s Fruit','Gaspack Auto',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/gaspack-auto','title','Ficha de catálogo')),'approved'),
  ('Heaven''s Fruit','Little Dwarf Auto',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/little-dwarf-auto','title','Ficha de catálogo')),'approved'),
  ('Heaven''s Fruit','Gullivert Auto',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/gullivert-auto','title','Ficha de catálogo')),'approved'),
  ('Heaven''s Fruit','Krokodile Auto',jsonb_build_array(jsonb_build_object('url','https://mercadodesemillas.com/product/krokodile-auto','title','Ficha de catálogo')),'approved'),
  ('La Maga','Matrona',jsonb_build_array(jsonb_build_object('url','https://lamaga.ar/shop/item/art/34','title','Ficha de catálogo')),'approved'),
  ('La Maga','Amazona',jsonb_build_array(jsonb_build_object('url','https://lamaga.ar/shop','title','Ficha de catálogo')),'approved'),
  ('La Maga','Onora',jsonb_build_array(jsonb_build_object('url','https://lamaga.ar/shop','title','Ficha de catálogo')),'approved'),
  ('Anfibio Cultivares','Anfibio CBD',jsonb_build_array(jsonb_build_object('url','https://anfibiosemillas.com/product-category/produccion/media-produccion/','title','Ficha de catálogo')),'approved'),
  ('Anfibio Cultivares','Banana Bruce Fast',jsonb_build_array(jsonb_build_object('url','https://anfibiosemillas.com/product-category/tipo/fast-version/','title','Ficha de catálogo')),'approved'),
  ('Anfibio Cultivares','Critical Kush Auto XL',jsonb_build_array(jsonb_build_object('url','https://anfibiosemillas.com/product/critical-kush-auto-xl/','title','Ficha de catálogo')),'approved'),
  ('Anfibio Cultivares','Dosidos Auto',jsonb_build_array(jsonb_build_object('url','https://anfibiosemillas.com/product/dosidos-auto/','title','Ficha de catálogo')),'approved')
on conflict (bank,variety) do nothing;

-- Más bancos regionales listados en Anfibio Semillas y marcas internacionales
-- documentadas; la procedencia es orientativa y no constituye homologación legal.
insert into public.seed_bank_catalog (name,origin_country,source_url,status)
values
  ('El Pampa Seeds','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Ren Hai','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Sindicato del Kush','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Rooster Club','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Hang On Genetics','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Anandamida Club','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Canndi','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Vultur Genetics','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Camalote Seeds','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Trikoma Sur','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Merkaba Seeds','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Mamua Seeds','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Bull Seeds','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Sur Genetics','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Calyx Seeds','Argentina','https://anfibiosemillas.com/product-category/tipo/','approved'),
  ('Arahand Seeds','Internacional','https://wecannacorp.com.ar/arahand/','approved'),
  ('The Big Roots','Internacional','https://anfibiosemillas.com/shop-banco-de-semillas-cannabis-argentina/','approved'),
  ('00 Seeds Bank','Internacional','https://anfibiosemillas.com/shop-banco-de-semillas-cannabis-argentina/','approved'),
  ('Big Buddha Seeds','Internacional','https://anfibiosemillas.com/shop-banco-de-semillas-cannabis-argentina/','approved'),
  ('Sticky Finger Seeds','Internacional','https://anfibiosemillas.com/shop-banco-de-semillas-cannabis-argentina/','approved')
on conflict do nothing;
