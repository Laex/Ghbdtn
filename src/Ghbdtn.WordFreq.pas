unit Ghbdtn.WordFreq;

{ Frequent words of English and Russian with their cost in quarter-bits:
  four times the negated base-2 logarithm of the share of running text the
  word makes up. The lists are generated from text of both languages. }

interface

uses
  Ghbdtn.Layout;

{ The cost of a lowercase word, or -1 when the word is not in the list. }
function WordCost(const ALower: string; ALang: TLangKind): Integer;

{ Whether some word of the list begins with the lowercase text. }
function HasWordWithPrefix(const ALower: string; ALang: TLangKind): Boolean;

implementation

uses
  System.SysUtils,
  System.Generics.Defaults,
  System.Generics.Collections;

type
  TWordTier = record
    Cost: Integer;
    Words: string;
  end;

const
  EnglishTiers: array[0..13] of TWordTier = (
    (Cost: 20; Words:
      'and of the '),
    (Cost: 24; Words:
      'a in to '),
    (Cost: 28; Words:
      'by for is on that '),
    (Cost: 32; Words:
      'all are as at be from i it not or this with you your '),
    (Cost: 36; Words:
      'about an but can do free has have he home if information may more my new no one other our page search site ' +
      'they time up us was we what which will '),
    (Cost: 40; Words:
      'admin also alter am android any api array asap awesome back bad been bool boolean brb btw business buy bye ' +
      'byte call case char class click client code com config const contact cool create css data date day debug ' +
      'delete demo directory docker double download drop else email error event exit fail false file find fine first ' +
      'float folder font form ftp function fyi game get git github gitlab gmail go good google great had health ' +
      'hello help here hey hi hide his how html http https i''ll idk imho imo index info insert install int integer ' +
      'into iphone item its json just key last like link linux list log login logout lol long mail main make me menu ' +
      'method most music name net news next nice nope now null object ok okay omg online only open org out over pass ' +
      'password path people play please pls plz post price procedure products property request response save see ' +
      'select send server service services settings setup show size so some sorry sql state stop string struct sure ' +
      'table test text than thank thanks their then there these thx top true two type unit update upload url use ' +
      'used user username value var view void warning web were when where who windows work world would wtf www xml ' +
      'ya yeah year yep yes youtube ' +
      'aren''t async await backend checkbox chmod chown cmake compose constexpr devops dockerfile dropdown enum eslint ' +
      'findstr frontend fullstack golang graphql grep hasn''t hotkey hotkeys ipconfig journalctl kafka kubectl linter ' +
      'mkdir mongodb msbuild netstat nginx nullptr oauth pods postgres powershell prettier pytest rebase redis ' +
      'refactor refactoring rmdir rustc scrollbar stash sudo systemctl they''d tooltip tracert tsconfig typeof typedef ' +
      'vite we''d webhook webpack weren''t wget '),
    (Cost: 44; Words:
      'access account add address after american area art available based because before being best between big ' +
      'black board book books both car care center change check children city comments community company computer ' +
      'control copyright could county current days design details development did digital does don''t down during dvd ' +
      'each ebay education end even family following forum found full games general government group guide her high ' +
      'him history hotel hotels house including international internet it''s items jan january know law level life ' +
      'line links local location made management many map media member members message much must national need ' +
      'network north number off office order own pages part per personal phone photo pictures place policy posted ' +
      'posts power prices privacy product program project public rate rating read real related report research ' +
      'reserved resources results return review reviews right rights said same school section security set sex she ' +
      'shipping shop shopping should sign since sites small software south special sports states store students ' +
      'subject such support system systems take technology terms that''s them think those three through times today ' +
      'total travel under united university usa using version very video want water way website well while white ' +
      'within without women years '),
    (Cost: 48; Words:
      'able above accessories act action activities added additional advanced again against age agreement air ' +
      'already always america analysis another application april archive areas around article articles arts ask ' +
      'association audio august australia author average away baby beach become below better blog blue body box ' +
      'browse building calendar california called canada card cards cars cart categories category cell central ' +
      'changes child china close club collection college color come comment committee common companies compare ' +
      'complete computers conditions conference content cost costs council country course court credit customer ' +
      'daily database david dec december delivery department description different direct director discussion ' +
      'display district done drive due east easy edition electronics energy english enter entertainment environment ' +
      'equipment estate events every example experience faq fax features feb february feedback few field files film ' +
      'financial five food format forums four france friend friends fun further future gallery garden gay gift girls ' +
      'give given god going gold got green groups hand hard having he''s head hot hours however human image images ' +
      'important include includes industry insurance interest island issue issues job jobs john join journal july ' +
      'june keep land language large latest learn learning least left legal less let library light limited listed ' +
      'listing little live living london look looking lot love low major making man mar march market marketing means ' +
      'medical meeting memory men messages microsoft might million mobile model money month months movie movies ' +
      'natural needs never night non note notice nov november oct october offer offers official old once options ' +
      'original others paper park party past pay payment performance period person photos picture plan planning ' +
      'point poker popular porn possible powered president press previous print private pro problem problems process ' +
      'professional profile programs provide provided provides put quality question questions quote radio range ' +
      'rates really recent record records red reference region register release reply reports required result road ' +
      'room rss run safety sale sales san say says schools science second self sell seller sep september series ' +
      'several shall share short side similar single social society solutions something source space specific staff ' +
      'standard star start status still stock stores stories story street student studies study sun tax team ' +
      'technical teen tell term texas there''s things thread title too tools topic track trade training try until ' +
      'updated upon users visit war washington we''ll weather week welcome west what''s whether why window working ' +
      'write yahoo yet york young '),
    (Cost: 52; Words:
      'ability abstract academic accommodation according across active activity actually addition administration ads ' +
      'adult advertise advertising advice africa agency agent ago airport album allow allows almost along ' +
      'alternative although amazon among amount anal animal animals annual answer answers anti anyone anything apple ' +
      'applications apply approach appropriate approved apr archives artist artists asia asian asked ass assessment ' +
      'assistance associated aug authority authors auto availability award awards background band bank bar base ' +
      'basic basis battery bay beautiful beauty bed behind believe benefits bid bill bin bit blood boards born ' +
      'boston boy boys brand brands break bring british brown browser budget build built bush button buying cable ' +
      'came camera cameras can''t canadian cancer capital career carolina cases cash casino catalog cause centre ' +
      'century certain channel chapter character charge chat cheap chicago chinese choice choose christian christmas ' +
      'church cities classic clear clothing cnet comes coming command commercial commission communication ' +
      'communications completed components condition connection consider considered construction consumer contains ' +
      'contents continue contract copy core corporate corporation countries courses cover created cross culture ' +
      'currently custom customers cut dance dark dating deal deals death debt decision deep default defined degree ' +
      'designed detailed develop developed device didn''t directly disclaimer discount disease distance distribution ' +
      'division document documents dog doing domain door downloads drug early earth economic edit editor educational ' +
      'effect effective effects either electronic employees employment engine engineering england enough ensure ' +
      'enterprise entire entry environmental especially est established etc eur europe european ever everyone ' +
      'everything evidence excellent except exchange executive existing expected express external extra eye face ' +
      'facilities fact faculty fall far fast father''s favorite feature featured federal fee feed feel fees feet ' +
      'female figure filter final finance fire fish fitness flash floor florida flowers focus follow football force ' +
      'foreign forms forward foundation french fri friday friendly front functions fund funds furniture gas george ' +
      'german germany getting gifts girl glass global gmt god''s golf goods grade grand graphics greater ground ' +
      'growth guest guides hair half hall happy hardware heart held here''s higher hill hit hold holiday homepage ' +
      'homes hope horse hospital hosting hour housing huge i''m idea ideas iii impact improve inc incest included ' +
      'income increase independent india indian individual industrial inn input inside instead institute interested ' +
      'interface internal introduction investment involved iraq ireland islands italy itself james japan japanese ' +
      'java jewelry joined jul jun keywords kids kind king king''s kingdom kit kitchen knowledge known lake larger ' +
      'las late later lead leading leave length lesbian let''s letter levels license likely lines listings lists loan ' +
      'loans located locations logo longer los loss lost lower ltd lyrics mac machine magazine mailing maintenance ' +
      'makes male man''s manager manufacturer maps mark mary master match material materials matter mature max ' +
      'maximum maybe mean medicine medium meet membership metal methods mexico michael middle miles military mind ' +
      'mini minutes mission mode models modern modified mon monday morning mortgage mother mountain move moving msn ' +
      'multi multiple names nature navigation near necessary needed networks newsletter nokia none normal northern ' +
      'notes nothing nude numbers often oh oil operating operation operations opinion opportunities opportunity ' +
      'option orders organization organizations otherwise outdoor output outside overall overview owner owners ' +
      'pacific pack package paid panel papers parents particular parties partner partners parts patients paul paypal ' +
      'pdf percent perfect peter phentermine phones photography php physical pics places plans plant player players ' +
      'playing plus points police policies political politics pool pop population port position positive potential ' +
      'practice pre present pressure pretty prev primary printer prior probably processing production programme ' +
      'programming projects properties proposed protection protein providing publication publications published ' +
      'publisher purchase purpose purposes pussy quick quite race rape rated rather ratings reader reading ready ' +
      'reason receive received recently recommended regional registered registration regular relations released ' +
      'releases remember remote rent rental rentals reported republic require requirements resolution resource ' +
      'responsibility responsible rest restaurants retail returns richard ring risk river robert rock role rooms ' +
      'round rule rules running safe sample sat saturday schedule score screen sea searches season secure seems seen ' +
      'selected selection sellers senior sense sent session sets sexy she''s ship ships shoes shown shows significant ' +
      'silver simple simply six skills skin smith solution someone son song sony soon sort sound sources southern ' +
      'spain speed sponsored sport spring stage standards stars started starting statement station statistics stay ' +
      'step storage strategy strong structure studio stuff style submit submitted subscribe success summary summer ' +
      'sunday super supplies supply survey taken takes taking talk target teaching tech technologies teens tel ' +
      'telephone television testing therefore thing third thomas though thought throughout thu thursday thus tickets ' +
      'tips together told took tool topics tour town toys trademarks traffic transfer transportation treatment tree ' +
      'trial trust trying tue tuesday turn types understand union unique units unless usb useful uses usr usually ' +
      'vacation valid valley values van various vehicle via videos views virginia virtual voice volume vote wall ' +
      'wanted watch ways wed wedding wednesday weeks weight went western whole wide william win wine winter wireless ' +
      'wish woman won''t wood word words works worldwide writing written wrote yellow you''ll you''re yourself youth ' +
      'zip '),
    (Cost: 56; Words:
      'abuse academy acc accept acceptance accepted accounting accounts accuracy achieve acid actions actual adding ' +
      'addresses administrative administrator adobe adults advance advantage adventure advertisement advisor affairs ' +
      'affiliate affiliates african agencies agents agree agreed agriculture ahead aid aids aim ain''t alabama alaska ' +
      'alert allowed alone alpha amateur amazing amendment americans amounts andrew andrew''s angel angeles anime ann ' +
      'announced announcements anonymous apartment apartments apparel appeal appear appears applicable applied ' +
      'approval approximately architecture argument arizona arms army aspects assembly assets assist assistant ' +
      'associate associates atlanta atom attack attention attorney auction auctions austin australian austria ' +
      'automatic automatically automotive ave avenue avg avoid aware babes bag bags balance ball banking banks bars ' +
      'baseball basket basketball bass bath batteries battle bbc bear beat became becomes bedroom began begin ' +
      'beginning behavior bell benefit beta beyond bible bids billion binding bird birth birthday block blogs blow ' +
      'boat bob bondage bonus bookmark bottom bought boxes brain branch brazil breakfast breaking breast brian ' +
      'bridge brief broadband broken brother brother''s brought bug buildings bureau bus businesses buyer bytes ' +
      'call''d calling calls camp campaign campus canon cap capacity cape careers carried carry cast cat caused cds ' +
      'cells census cent centers certainly certificate certificates certification certified chain chair chairman ' +
      'challenge chance changed changing characters charges charles chart charts checkout chemical chief chris ' +
      'christ circuit cisco civil claim claims classes classical classifieds clean cleaning clearly clients clinical ' +
      'clip clips clock closed clothes clubs coast cock codes coffee cold collectibles colorado colors colour ' +
      'columbia column combination combined comfort comics commerce communities compact compared comparison ' +
      'compatible competition competitive completely complex compliance component comprehensive computing con ' +
      'concept concerned concerns conduct configuration congress connect connected conservation constitutes ' +
      'consulting contacts contain contained containing contemporary context continued continuing controls ' +
      'convention conversion copies corner correct couldn''t count counter couple coverage covered covers cream ' +
      'creating creation creative credits creek crime criminal criteria critical cruise crystal cultural cum cup ' +
      'currency cvs cycle dakota dallas damage dan daniel dates daughter dave davis dead dealer decided decisions ' +
      'dedicated defense define definition degrees del delivered dell delta demand departments depth des described ' +
      'designated designer designs desk desktop despite destination detail determine determined dev devel developer ' +
      'developing devices diamond dick dictionary die died diego diet diff difference difficult dining dinner ' +
      'direction directions directors disc discover discuss discussions disk disney displayed distributed dna doc ' +
      'doctor documentation dogs dollar dollars domestic don dot draft dream dress drink driver drivers drives ' +
      'driving drugs dry dsl dual duty dvds dynamic earlier easier easily eastern eat economics economy edge ' +
      'editorial effort efforts eight election electric electrical element elements eligible emergency emperor''s ' +
      'employee empty enable encyclopedia ended ending ends enjoy enlarge enterprises entries equal equity eric ' +
      'errors essential estimated estimates euro evaluation evening evil evolution exactly examples exclusive ' +
      'exercise exist expect expert experts explore exposure expression extended extension extreme eyes facility ' +
      'factor factors factory facts failed failure fair faith falls families famous fan fans fantasy faqs farm ' +
      'fashion faster fat father favorites fear feeds feeling felt festival fiction fields fight figures filed fill ' +
      'films finally finding finish finished firm firms fishing fit fix fixed flag flat flight flights flow flower ' +
      'fly followed follows foot forced forces ford forecast forest forgot former fort fourth frame frames framework ' +
      'francisco frank freedom frequency frequently fresh fuck fucking fuel fully functional funding funny gain ' +
      'galleries gambling gaming gamma gave gear gender gene generally generated generation generic georgia gets ' +
      'gives giving goal goals goes golden gone gps graduate grant graphic gratis greatest grow growing guarantee ' +
      'guaranteed guess guidelines guitar guy guys handle handling hands happen hardcore harry hawaii he''ll ' +
      'headlines healthcare healthy hear heard hearing heat heavy height helpful helps henry hentai hidden highest ' +
      'highly hills himself hip hire historical hits hiv hole holidays hong host household houses houston hunter i''d ' +
      'i''ve ibm ice icon ideal identified identify identity illinois immediately implementation import importance ' +
      'improved improvement inch inches increased increasing indeed indiana individuals industries influence ' +
      'informed infrastructure initial injury ink installation installed instance instant institutions instructions ' +
      'instruments integrated integration intel intelligence intended interactive interesting interests interior ' +
      'interracial interview introduced iowa ipod irish iron isbn israel issued italian jack jackson javascript jazz ' +
      'jersey jesus jim joe johnson joint jones joseph judge jump junior justice kansas keeping kelly kentucky kept ' +
      'keyword kinds knew kong korea lab label labor laboratory lack ladies lady languages laptop largest laser ' +
      'latin laws lawyer lawyers layer lcd leader leaders leadership leads league leather led lee legislation les ' +
      'letters liability libraries licensed lighting lights limit lingerie listen literature lives llc load logged ' +
      'looked looks lord lots louis louisiana love''s lowest luxury machines magazines magic maine maintain ' +
      'maintained majority manage managed manner manual manufacturers manufacturing marine marketplace markets ' +
      'marriage married martin maryland mass massachusetts matching math matrix matters meaning measure measures ' +
      'meetings men''s mental mentioned merchant met miami michigan mid mike milf miller min mine minimum minister ' +
      'ministry minnesota minor minute miscellaneous miss missing missouri mix mixed module mom moment monitor ' +
      'monitoring monthly moon mostly mother''s motion motor motorola mount mouse moved movement multimedia museum ' +
      'musical myself naked named napoleon''s nation nations native nearby nearly negative netherlands networking ' +
      'newsletters newspaper nine nor noted nuclear nursing nutrition objectives objects obtain obtained ocean ' +
      'offered offering officer officers offices officials ohio oklahoma older on''t one''s ones ontario onto opening ' +
      'operator opinions optical optional oral orange ordering oregon origin originally orlando outdoors owned ' +
      'packages pain pair palm panasonic paperback parameters parent paris parking parks participants participation ' +
      'particularly partnership passed patch patient pattern patterns payments pda peace peak pennsylvania perform ' +
      'performed perhaps permalink permanent permission permit personnel persons pet pets pharmacy phase ' +
      'philadelphia philosophy phoenix physics pic pick piece pieces pierre''s pink placed planet plants plastic ' +
      'platform played pocket poetry poor porno portable portal portfolio positions postal poster posters posting ' +
      'powerful practical practices premium preparation prepared prescription presence presentation presented ' +
      'prevent prevention preview previously pricing prime principal principles printed printers printing prints ' +
      'priority procedures processes produce produced professionals professor profiles profit progress promote ' +
      'promotion proof proper proposal protect protected protocol provider providers provision provisions pst ' +
      'publishing pubmed quantity quarter queen query quickly quotes racing rain random rank rare ratio ray reach ' +
      'readers reality reasonable reasons recipe recipes recommend recommendations recorded recording recovery ' +
      'recreation reduce reduced reduction refer references referred regarding regions regulation regulations ' +
      'relationship relationships relative relevant relief religion religious remain remains removal remove removed ' +
      'repair replacement replies reporting represent representative requests requires reserve residential residents ' +
      'resort respect respective restaurant returned revenue reviewed revised revision rich ride rings ringtones ' +
      'rise roll rom root rose route row royal runs rural russia russian saint salt samples samsung santa satellite ' +
      'savings saw saying scale scene scheme sciences scientific scotland scott script seat seattle sec secondary ' +
      'seconds secret secretary sections sector seeing seeking seem selling senate separate sequence serial serious ' +
      'serve served servers serving setting seven sexo sexual sha''s shape shared shares sharing sheet shemale shirt ' +
      'shirts shops shot showing signal signature signed signs singapore singles sitemap situation ski skip sky ' +
      'sleep slightly slow smart smoking snow soccer soft sold solid sometimes songs sorted soul sounds spa spam ' +
      'spanish speak speaker speakers specials species specifically specifications specified specs speech spend ' +
      'spent spirit sponsor spot springs square src stand standing stated statements static stations stats steel ' +
      'steps steve stone straight strategic strategies stream strength stress structures sub subjects subscription ' +
      'successful suggest suggested suggestions suite suites supplied suppliers supported supports surface surgery ' +
      'sweet switch sydney tables tag tags talking tape task taxes taylor tea teacher teachers teams techniques ' +
      'temperature ten tennessee tennis tests theater theatre theme themselves theory therapy thinking thoughts ' +
      'thousands ticket tim tip titles tits toll tom toronto touch tourism tours toward towards toy trackback ' +
      'tracking trademark trading traditional train transit translation transport trees trends tried trip ' +
      'tripadvisor truck truth turkey turned ultimate understanding universal unknown updates upgrade upper ups ' +
      'urban usage usd utah utilities utility variable variety vegas vehicles vendor vhs viagra vice victoria viewed ' +
      'viewing village vintage violence virus vision visitors visual vol votes voyeur wait waiting wales walk wants ' +
      'warranty wars waste watches wear webmaster websites weekend weekly whale''s whatever wheel where''s who''s ' +
      'wholesale whom whose wife wild williams wilson wind winning wire wisconsin woman''s won wonderful worked ' +
      'workers workshop worth wouldn''t writer wrong xbox xxx yesterday zealand zero zone zoom zum '),
    (Cost: 60; Words:
      'abc abroad absence absolute absolutely acceptable accessibility accessible accessory accident accordance ' +
      'accurate achieved achievement acquisition acres acrobat acting actor acts adam adams adapter addressed adds ' +
      'adequate admission admissions adopted adoption adventures advisory affect affected affordable afghanistan ' +
      'afternoon aged agenda ages agreements agricultural ahab''s aircraft airline airlines alan alarm albert alberta ' +
      'albums alcohol alerts alex alexander algorithm alive allen alliance allocated allowing alternate aluminum ' +
      'alumni amd amended amp amsterdam analog analyst ancient anderson andy angels angle animation anna anne ' +
      'anniversary annotation announcement anthony antique antiques antonio anytime anyway anywhere aol apache apart ' +
      'apparently appearance appeared appearing appendix appliances applicant applies applying appointed appointment ' +
      'appreciate approaches arab arcade arena argentina arguments arkansas arm armed arrangements arrival arrived ' +
      'arthur asking asp aspect asset assigned assignment associations assume assumes athletic atlantic atmosphere ' +
      'attached attachment attacks attempt attend attendance attorneys attractions attribute attributes aud audience ' +
      'audit aunt''s authentication authorities authorized automated avatar aviation awarded awareness babe babies ' +
      'backup baker balls baltimore bands bandwidth bang bankruptcy banner barbara bargain barry baskets bathroom ' +
      'bears beast beastiality becoming bedrooms beds beer begins behalf behaviour belgium believed believes belt ' +
      'ben berlin bestiality bet betting bidding bigger biggest bike billing bills billy bio biography biological ' +
      'biology birds birmingham bits biz blackjack blank blind blocks blogger blonde blowjob blowjobs blues ' +
      'bluetooth blvd bmw boats bodies bold bond bonds bone boobs booking boost boot boots booty border boss bottle ' +
      'bound boundary bowl brass bread breaks breasts bright bringing brings bristol britain broad broadcast broker ' +
      'brothers bruce buddy buffalo buffer bugs builder bukkake bulgaria bulk bulletin burn burning busty busy butt ' +
      'buttons buyers cabinet cables cache cached caesar''s cafe cake cal calculate calculated calculator cam ' +
      'cambridge camcorder campbell camping cancel candidate candidates candy capabilities capability capable caps ' +
      'captain capture carbon carefully caribbean carrier carrying carter cartoon cartoons cartridge casinos castle ' +
      'casual catalogue catch catering catholic cats caught causes celebrity cellular centres ceo chairs challenges ' +
      'chamber champion championship channels chapters characteristics charged charger charity charlie charlotte ' +
      'charter cheats checked checking checks cheese chemicals chemistry cherry chest chevrolet chicken childhood ' +
      'chile chip chips chocolate choices choosing chosen christopher chronic churches cialis cincinnati cinema ' +
      'circle circumstances citizen citizens citysearch clark classics classification classified classroom clause ' +
      'clay clearance cleveland clicking climate clinic clinton closely closer closing cloudy cluster coach coastal ' +
      'cocks coins collaboration collect collectables collected collections colleges collins columbus columns combat ' +
      'combine comedy comfortable comic commands commentary commissioner commit commitment committed committees ' +
      'commons communicate compaq compensation compiled complaint complaints completion comply composition ' +
      'concentration concepts concern concerning concert conclusion concrete conducted conferences confidence ' +
      'configure confirm confirmed conflict connecticut connections consent consequences conservative consideration ' +
      'considering consistent consists console consolidation constant constitution consultant consultants ' +
      'consultation consumers consumption contest continental continues continuous contractor contractors contracts ' +
      'contrast contribute contributed contribution contributions controlled controller convenient conversation ' +
      'convert converted converter cook cookies cooking cooling cooperation coordinator copper correction ' +
      'corrections correctly corresponding costa cotton counsel counseling count''s counties country''s counts couples ' +
      'coupons courts covering cpu crack craft crafts craig crash crazy creates crew crisis crm crown cruises cst ' +
      'cuba cumshot cumshots curriculum customize cute cuts cutting cyprus czech dad damages dancing danger ' +
      'dangerous databases dated daughter''s day''s deadline dealers dealing dean dear debate debian decide deck ' +
      'decrease def defence definitely definitions delaware delay deliver deluxe democracy democratic demonstrate ' +
      'den denmark dennis density dental denver dependent depending depends deposit depression deputy der derived ' +
      'describe describes descriptions desert designers desire desired desktops destinations detection determination ' +
      'detroit deutsch developers developments devil diabetes diagnosis dial diary dicke diesel differences digest ' +
      'dildo dimension dimensions directed directories dirty disabilities disability disabled disaster disclosure ' +
      'discounts discovered discovery discrimination discussed diseases dish disorders displaying displays districts ' +
      'diverse diversity divided divorce doctor''s doctors dodge doen''t dolls domains donald donate donations dont ' +
      'doors dora''s dose doubt douglas downtown dragon drama draw drawing drawn dreams drinking driven drum dublin ' +
      'duke''s duration dust dutch duties dynamics eagle ear earn earnings earrings ease eating ebony echo edinburgh ' +
      'edited editing editions editors edt edward edward''s effectively effectiveness efficiency efficient egg egypt ' +
      'elected elections electricity elementary eligibility elite elizabeth elsewhere emails emerging emissions ' +
      'emotional emphasis empire employed employer employers enabled enables encourage enemy enemy''s enforcement ' +
      'engineer engineers engines england''s enhance enhanced enjoyed entered entering entirely entitled entity ' +
      'environments epa epinions episode epson equation equipped equivalent era ericsson erotic escape essays ' +
      'establish establishment estimate ethernet ethics ethnic evaluate eve eventually everybody everyday exact exam ' +
      'examination examine exceed excel excellence exception excess exciting execution exhibit exhibition existence ' +
      'exists exp expand expanded expansion expectations expense expenses expensive experienced experiences ' +
      'experiment experimental experiments expertise explain explained explanation explorer export exposed expressed ' +
      'extend extensive extent extras extremely fabric faces facial facing fairly familiar fantastic farmers fault ' +
      'favourite favourites featuring federation fell fellow fetish fiber fifth fig fighting filing filled filters ' +
      'financing finder findings finds finger finland firefox fiscal fits flags flashing flexibility flexible flood ' +
      'florist fluid flying focused folk folks foods forever forget forgotten formal formation formats formed ' +
      'formula forth fortune''s foster foto founded fox franchise francis franklin fraud fred fruit functionality ' +
      'fundamental funded funeral gang gap garage gardens gary gate gateway gcc generate generator genetic genre ' +
      'genuine geographic geography ghost giant glad glance glasses globe glory glossary gnu gonna gordon gourmet ' +
      'governance governments governor grace grades graham granted grants graph grass gray greece greek greg grey ' +
      'grid gross grounds grove grown guard guardian guestbook guests guidance guinea gulf gun hairy hamilton ' +
      'hampshire handbook happened happens harbor hardcover harris hat hate haven''t header heads healing heart''s ' +
      'hearts heating heaven heaven''s heights hell helped helping hence henry''s heritage herself highlights highway ' +
      'hilton hist historic hobbies hockey holdem holder holders holding holds hollywood holy honda honor hop horror ' +
      'horses hospitals hosted howard hrs humans humor hundred hundreds hungary hunt hunting hurricane hurt husband ' +
      'husband''s hybrid ian icons idaho identification ignore ill illegal illustrated imagine imaging img immediate ' +
      'immigration implement implemented implementing implications impossible improvements improving in''t incident ' +
      'incorporated increases independence indexed indicate indicated indicates indicators indonesia indoor infant ' +
      'infection ing ingredients initiative initiatives injuries inner innovation innovative inquiry insider insight ' +
      'inspection institution institutional instruction instructor instrument integrity intellectual intelligent ' +
      'inter interaction intermediate interpretation interviews introduce inventory investigation investing ' +
      'investments investor investors invited involvement involves involving iran iraqi isn''t iso jacket jane jason ' +
      'jay jean jeff jennifer jerry jessica jet jewellery jewish jimmy johnny jokes jon jonathan jordan jose ' +
      'journals journey joy judgment jurisdiction karen kate keeps keith ken kent kenya kernel kerry kevin keyboard ' +
      'keys kick kid kill kill''d killed kim kings kiss kits knowing knows korean labels labour labs lady''s laid ' +
      'lakes lamp lan lands landscape lane laptops larry lat latina latter launch launched laura lawrence lay layout ' +
      'lbs leaf learned lease leaves leaving lecture leg legacy legend legislative legs leisure lens lesbians lesson ' +
      'lessons lets lewis lib liberal liberty licensing lie lies lifestyle lifetime lift limitations limits ' +
      'limousines lincoln linda linear linked liquid lisa listening literary livecam lived loaded loading locate ' +
      'lock lodge lodging logic logos loop lose losses lounge lov''d loved lovely luck lucky lunch machinery mad ' +
      'madison magnetic mainly maintaining maker makers malaysia mall managers managing manchester manga mapping ' +
      'marc margaret maria marie marked marks mars marshall mary''s massage massive master''s masters matches ' +
      'mathematics matt matthew mayor meal meant measured measurement measurements meat mechanical mechanism ' +
      'mechanisms med medication medline meets melbourne memorabilia memorial memories mens mention merchandise ' +
      'merchants mercury mesh messenger meta metabolism meter metro mexican mhz micawber''s micro mile milfhunter ' +
      'milfs milk mill millions milwaukee mining minority mint mirror misc missed mississippi mit mod modeling modem ' +
      'moderator modes modify modules molecular monitors monster montana moore moral morgan mortgages motorcycle ' +
      'motors mountains mouth moves mpeg mph municipal murder muscle mutual mysql mystery n''s nancy narrow nasa ' +
      'nashville nationwide nature''s navigate navy nba nearest nebraska nec necessarily neck neighborhood neither ' +
      'nelson nevada newest newly newspapers nfl nick night''s nights nikon nintendo nipples nobody node noise ' +
      'normally northwest norway notebook notebooks noticed notices notification notify nova novel nsw numerous ' +
      'nurse nutten oak objective obligation observations observed obvious obviously occupation occur occurred ' +
      'occurs odds offline offset oldest ongoing opened opens opera operate operated operational operators ' +
      'optimization oracle ordered ordinary organic organisation organisations organized orgy orientation oriented ' +
      'orleans other''s ourselves outcome outcomes outlet outlook outstanding overnight overseas ownership oxford ' +
      'packaging packard packet pad paint painting pakistan palace pan pants par para paradise paragraph parallel ' +
      'parameter parliament partial participate participating partly passenger passing passion pat patches patent ' +
      'patrick payday paying pci pcs pdas pdt pearl pee peer peggotty''s pen penalty penis pension people''s pequod''s ' +
      'percentage performing periods perl permitted personally personals perspective phil philip philippines philips ' +
      'photographs phrase physician physicians piano picks pill pills pilot pin pine pioneer pipe pipeline ' +
      'pittsburgh pizza placement plain plane planned plasma plate plates platforms platinum plays playstation plaza ' +
      'pleased pleasure plenty plot plug pmid poems poland polish poll polls pollution popularity portion portions ' +
      'portland ports portugal possibility possibly postage postposted pot potter pottery pound pounds pour poverty ' +
      'powers prayer precision prefer preferences preferred pregnancy pregnant preliminary premier prepare ' +
      'presentations presents priced pride primarily prince prince''s princess principle printable prison prize ' +
      'probability proceedings processed processor producer producing productions productivity profits programmes ' +
      'progressive prohibited promise promoting promotional promotions properly proposals proteins proud prove ' +
      'proven province psp psychology pub publish publishers puerto pull pulse pump pupils purchased purchases ' +
      'purchasing pure purple pursuant push putting puzzle python qty qualified quarterly que quebec queries quest ' +
      'quiet rack radar radiation rail raise raised raising ram ran ranking rapid raw reached reaction reads realize ' +
      'rear receipt receiver receiving reception recognition recognize recognized recommendation recorder ' +
      'recruitment reducing ref reflect reform refund reg regard regardless regards registry regularly regulatory ' +
      'rehabilitation relating relation relatively reliability reliable remaining rep repeat replace replaced ' +
      'reporter representation representatives represented represents reproduction republican requested requirement ' +
      'res rescue researchers reservation reservations reserves residence resident resistance resorts respectively ' +
      'respond responses responsibilities restricted restrictions resulting resume retirement revealed revenues ' +
      'reverse reviewer revolution rhode rice richmond rick rico ridge riding ringtone rising risks roads rob ' +
      'roberts robot rod roger roles rolling roman romance romantic rome ron roof roses ross router rpm rubber rugby ' +
      'rush russell ryan sacramento sad safari salary sam samuel sand sarah satisfaction satisfied saudi saved ' +
      'saving scan scenes scheduled schedules scholarship sci scientists scope scores scottish screening scripts ' +
      'seal sealed sean searching seats secrets sectors securities seed seek seeker seemed segment semester semi ' +
      'seminar seminars senator sending sensitive sensor sentence seriously serves sessions settlement severe sexcam ' +
      'shadow shareware sharp shaved she''ll sheets shell shift ship''s shipped shit shock shoe shoot shooting shopper ' +
      'shoppers shorts shots showed shower showtimes sick sides siemens sierra sight signals significantly silent ' +
      'silk simon simpson simulation sin sir sister sit sitting situations sized sizes skill slide slip slot slowly ' +
      'smaller smile smoke smooth sms socket soil solar soldiers sole solo solve somewhat somewhere son''s sons ' +
      'southwest sov''s spaces spanking speaking specialist specialists specialty specification specify spectrum ' +
      'spending spin spiritual split sponsors sporting spray spread spy spyware sri stability stable stainless ' +
      'stamps stands starts statistical stephen stereo sterling steven stewart stick stocks stopped stored storm ' +
      'strange streets strike strip strongly structural studied studios stupid styles sublime submission ' +
      'subscriptions subsection subsequent substance substances substantial successfully suck sufficient sugar ' +
      'suggests suit suitable sum summit superior supplement supplements supplier supporting supposed supreme ' +
      'surprise surrounding surveys survival susan suspension sustainable sweden swedish swimming swing swiss ' +
      'switzerland symbol symbols symptoms syndrome syntax tab tabs taiwan talent talks tall tampa tank targets ' +
      'tasks taste taught teach technique telecom telecommunications telling tells template templates temple ' +
      'temporary tend terminal territory terrorism terry tested testimonials textbooks thai thailand theft themes ' +
      'thermal they''ll they''re thick thin thompson thongs thousand threads threat throat throw thumbnail tie tiffany ' +
      'tiger tight till timon''s tiny tion tissue tobacco toe tokyo tomorrow tone tones tonight tony toshiba totally ' +
      'tough tourist tournament tower towns toyota tracks tradition trail trailer trailers trained tranny trans ' +
      'transaction transactions transition transmission traveler treat treated trembl trend trials trips troops ' +
      'tropical trouble trucks truly trusted tube turn''d turning turns tutorial tutorials tvs twenty twice twiki ' +
      'twin typical typically ukraine ultra unable und undergraduate underground unfortunately uniform uniprotkb ' +
      'universe universities unix unlike unlimited unsubscribe upcoming upskirt urw usc usual utc v''s vacations ' +
      'vacuum valentine valuable vancouver variables vary vat vbulletin vector vendors venture venue verify vermont ' +
      'versions versus vertical verzeichnis victims victory vietnam villa vinyl violation virgin visa visible ' +
      'visited visiting visitor visits vista vital vitamin voip voltage volunteer volunteers von voting wake walker ' +
      'walking wallpaper wallpapers walls ward warehouse warm warren watching waters wave wayne weak wealth weapons ' +
      'webcam weblog welfare wells wet wheels whenever whereas widely width wife''s wiki wikipedia wildlife willing ' +
      'wing wings winner winners wins wisdom wise wishlist witness wolf womens wonder wooden woods worker workplace ' +
      'workshops world''s worry worse worship worst wow wright writers writes wyoming yard yards yield yoga you''d ' +
      'you''ve yours zov''s '),
    (Cost: 64; Words:
      'aaa aaron abandoned abilities aboriginal abortion abs absent abstracts academics accepting accepts accessed ' +
      'accessing accidents accommodate accommodations accompanied accomplished accordingly accountability ' +
      'accreditation accredited accurately accused acdbentity ace acer achieving acids acknowledge acoustic acquire ' +
      'acquired acre activated activation actively actors actress acute ada adapted adapters addiction additionally ' +
      'additions addressing adelaide adidas adipex adjacent adjust adjustable adjusted adjustment adjustments ' +
      'administered administrators admit admitted adopt advances advantages adverse advertisements advertiser ' +
      'advertisers advise advised advocacy advocate aerial aerospace affecting affects affiliated affiliation afford ' +
      'afraid aggregate aggressive aging agrees aimed aims airfare airports aka albania albany albuquerque alfred ' +
      'algebra algeria algorithms ali alias alice alien alignment all''s alleged allergy allied allocation ' +
      'alphabetical alpine alt alternatives alto amanda amber ambien amend amendments amenities americas amino ' +
      'amongst ampland amplifier amy an''t ana anaheim analyses analysts analytical analyze anatomy anchor andale ' +
      'andrea andreas andrews anger angry animated annex announce announces annually another''s answer''d answered ' +
      'answering antenna anticipated antigua antivirus anxiety anybody anymore app apparent appeals appliance ' +
      'applicants appointments appraisal appreciated appreciation approve approx approximate apps aqua arabia arabic ' +
      'arbitrary arc arch architect architects architectural archived arctic arg argue argued arise arising ' +
      'arlington arm''d armenia armstrong arnold arrange arranged arrangement arrest arrested arrive arrow arthritis ' +
      'artificial artistic artwork ascii ash ashley aside asin asks assault assess assessed assessing assessments ' +
      'assign assignments assisted assumed assuming assumption assumptions assurance assure asthma astronomy athens ' +
      'athletes athletics ati atlas atm atomic attach attachments attempted attempting attempts attended attending ' +
      'attitude attitudes attract attraction attractive auckland audi aurora aus authentic authorization automation ' +
      'automobile autos autumn avi axis aye bachelor backed backgrounds bacteria bahamas bahrain bailey balanced ' +
      'bali balloon ban bangbus bangkok bangladesh banish''d banners baptist barbados barcelona bare barely bargains ' +
      'barnes barrel barrier barriers baseline basement bases basically basics basin bat batch bathrooms batman ' +
      'battlefield bbw bdsm beaches beads beam bean beans bearing beatles beats beauty''s beaver bedding bee beef ' +
      'begun behavioral beijing belarus belief beliefs belize belkin belly belong belongs bench bend beneath ' +
      'beneficial benjamin bennett benz berkeley bermuda bernard berry besides bestsellers beth betty beverage ' +
      'beverages beverly bias bibliography bicycle bidder bikes bikini binary bind bingo biographies biol bios ' +
      'biotechnology bishop bitch bizarre bizrate blackberry blade blair blame blast blend blessed bloggers blogging ' +
      'bloomberg boat''s bobby body''s bolivia bomb bon bones boob bookings bookmarks bookstore boom booth borders ' +
      'boring borough bosnia botswana bottles boulder boulevard boundaries bow bowling boxing boy''s bra bracelet ' +
      'bracelets brad bradford bradley brake branches brandon brazilian breakdown breath breathing breed breeding ' +
      'breeds brick bridal bride bridges briefing briefly brighton brilliant brisbane britannica britney ' +
      'broadcasting broadway brochure broke brokers bronze brooklyn brooks browsers browsing brunette brunswick ' +
      'brush brussels bryan bubble buck buf builders builds bulgarian bull bullet bunch bundle burden buried burner ' +
      'burns burton butler butter butterfly butts buzz cab cabin cabinets cad cage calcium calculation calculations ' +
      'calculators calendars calgary calibration calm cambodia camcorders camel cameron campaigns camps cams canal ' +
      'cancellation candle candles cant canvas canyon capitol captain''s captured cardiff careful carey cargo caring ' +
      'carl carlos carnival carol carpet carriers carries carroll cartridges cashiers casio cassette casting ' +
      'catalogs catherine cattle causing caution cave cayman cbs cdt cedar ceiling celebrate celebration celebrities ' +
      'celtic cemetery cents centuries ceramic ceremony cet cfr cgi chad chains challenging chambers champions ' +
      'championships chan chances chaos chapel characteristic charleston charm chase cheaper cheapest cheat ' +
      'checklist cheers chef chelsea chem chen cheque chess chester chi chick chicks child''s children''s childrens ' +
      'cholesterol chorus chose christianity christians christina christine chrome chronicle chronicles chrysler ' +
      'chubby chuck cia ciao cigarette cigarettes circles circuits circular circulation citation citations cite ' +
      'cited citizenship civic civilian claimed claire clan clarity clarke cleaner cleaners clerk clicks climbing ' +
      'clinics clocks clone closest closure cloth cloud clouds cms cnn coaches coaching coal coalition coat cod ' +
      'coding cognitive cohen coin col cole coleman colin collaborative collapse collar colleagues collecting ' +
      'collective collector colombia colonial colored colours columnists combinations combines combining combo comm ' +
      'commander commodity commonly commonwealth comp companion comparable comparative comparing comparisons ' +
      'compatibility compete competing competitions competitors compilation compile compiler complement completing ' +
      'complexity compliant complicated complications composed composer composite compound compounds compressed ' +
      'compression computational concentrations concerts concluded conclusions conditioning condo conducting ' +
      'conferencing confident confidential configured confirmation conflicts confused confusion congo ' +
      'congratulations congressional conjunction connecting connectivity connector connectors cons consciousness ' +
      'consecutive consensus consequence consequently considerable considerations considers consist consistently ' +
      'consisting consoles consolidated consortium conspiracy constantly constitute constitutional constraints ' +
      'construct constructed consult consultancy contacted container containers contests contracting contrary ' +
      'contributing contributors controllers controlling convenience conventional conventions cookbook cookie cooler ' +
      'cooper cooperative coordinate coordinates coordination copied copying copyrighted copyrights coral cord ' +
      'cordless corn cornell cornwall corp corporations corps correlation correspondence corruption cos cosmetic ' +
      'cosmetics costume costumes cottage counters counting coupled coupon courage courier courtesy cow cowboy cox ' +
      'crap creativity creator cricket crimes criticism critics croatia crop crops crossing crowd crucial cruz cry ' +
      'cube cuisine cult cultures cumulative cups cure curious curve custody customized customs cyber cycles cycling ' +
      'cylinder daddy dairy dale dam damaged damn damn''d danish danny dans dare darkness darwin das dash davidson ' +
      'dawn dayton ddr dealtime death''s deaths debut decade decades decent declaration declared decline decor ' +
      'decorating decorative decreased deemed deeper deeply deer defeat defects defend defendant deficit defines ' +
      'defining delayed delays deleted delhi delicious delivering delivers dem demands democrat democrats ' +
      'demonstrated demonstration denied deny departure depend deployment deposits depot dept derby describing ' +
      'deserve designing desperate destroy destroyed destruction detect detected detector determines determining ' +
      'deutsche developmental deviant devil''s devon devoted diagnostic diagram dialog dialogue diameter diamonds ' +
      'diana diane dicks dies dietary differ differential difficulties difficulty dig digit dildos dimensional ' +
      'diploma dir directive dirt dis disable disagree discharge discipline disclaimers disco discounted discretion ' +
      'discs discusses discussing dishes disks disorder dispatched disposal dispute dist distinct distinction ' +
      'distinguished distribute distributions distributor distributors disturbed div dive divide divine diving ' +
      'divisions divx diy dns docs documentary documented dod doe doesn''t doll dom dominant dominican donation donna ' +
      'donor dos doug downloadable downloaded downloading dozen dpi drag drain dramatic drawings dresses drew dried ' +
      'drill drinks dropped drops drums drunk duck dude duke dump duncan duo durable durham dying eagles earl earned ' +
      'ears earthquake easter eau ebook ebooks eclipse eco ecological ecology ecommerce ecuador eddie edges edmonton ' +
      'eds educators edwards efficiently eggs egyptian ejaculation elder elderly electron elegant elevation ' +
      'eliminate ellen ellis elvis embassy embedded emily eminem emirates emission emma emotions enabling encoding ' +
      'encounter encouraged encouraging encryption endif enemies eng engage engaged engagement enhancement enjoying ' +
      'enlargement enormous enquiries enquiry enrolled enrollment ensures ensuring ent entertaining entities ' +
      'entrance entrepreneur envelope enzyme epic episodes equality equally equations erp escort escorts espn essay ' +
      'essence essentially essentials essex establishing estates estonia eternal ethical ethiopia eugene euros eva ' +
      'eval evaluated evaluating evans everywhere evident examined exams exceptional exceptions excerpt excessive ' +
      'exchanges excited exclude excluded excluding exclusively excuse execute executed executives exempt exemption ' +
      'exercises exhaust exhibitions exhibits exotic expanding expansys expenditure expenditures expires explains ' +
      'explicit explicitly exploration exploring expo exports expressions ext extending extends extensions exterior ' +
      'extract extraction extraordinary eyed fabulous faced facilitate failing fails failures fairy fake fallen ' +
      'falling fame fancy farmer farming farms fastest fatal fate favor favors fbi fcc fda fear''d fed feeding ' +
      'feelings feels fellowship females fence ferry festivals fever fewer fifty fighter fighters fiji filename ' +
      'filling filtering finances findlaw finest fingering fingers finishing finite finnish fired fires firewall ' +
      'fisher fisheries fist fisting fitted fitting fixes fixtures flame fleet flesh flickr flip floating flooring ' +
      'floors floppy floral florence florists flows floyd flu flux foam focuses focusing fog fold folders folding ' +
      'fonts foo fool footage footwear forecasts forestry forests fork formatting formerly forming fortune forty ' +
      'fotos foundations founder fountain fraction fragrance fragrances framed frederick freebsd freelance freely ' +
      'freeware freight frequent friend''s friendship frog frontier frozen fruits fucked fujitsu fundraising funk fur ' +
      'furnished furnishings furthermore fusion futures fwd gadgets gained gains galaxy gamecube gamespot gangbang ' +
      'garbage gardening gates gather gathered gathering gauge gazette gba gbp gdp geek gel gen genealogy general''s ' +
      'generating generations genes genesis genetics geneva genius genome genres gentle geo geographical geological ' +
      'geometry ghana ghz giants gibson gif girlfriend gis glasgow glen glenn gloucester''s gloves gmbh gnome gods ' +
      'gore gorgeous gospel gothic goto gotta gotten governing governmental governor''s gpl grab graduates graduation ' +
      'grain grammar grande graphical graphs gras gratuit grave gravity greatly greeting greetings gregory grew ' +
      'grill grip grocery gsm gst guam guarantees guatemala gui guided guild guilty guitars guns gym habitat hack ' +
      'hacker hadn''t haiti halloween ham hammer hampton handbags handed handheld handhelds handjob handled handles ' +
      'handy hang hanging hans happening happiness harbour harder hardly harm harmony harold harper harrison hart ' +
      'hartford harvard harvest harvey hats haven hawaiian hawk hazard hazardous hazards hdtv he''d headed headers ' +
      'heading headline headphones headquarters headset hearings heather heavily hebrew helen helena henderson ' +
      'herald herbal herbs hereby herein hero heroes hewlett hierarchy highland highlight highs hiking hindu hints ' +
      'hired hiring hispanic hitachi hobby holdings holes holland holly holmes homeland homework hon honduras honest ' +
      'honey honolulu honors honour''d honour''s hood hook hopefully hopes hoping hopkins horizon horizontal hormone ' +
      'horn horny horse''s hose hospitality hosts hotmail hottest hour''s hourly households housewares howto href hub ' +
      'hudson hugh hughes hull humanities humanity humidity hung hungarian hwy hydrocodone hydrogen hypothesis ' +
      'iceland icq ict ide identical identifier identifies identifying ieee ignored illness illustration ' +
      'illustrations imagination immune impacts imperial implied implies imported imports imposed impressed ' +
      'impression impressive inappropriate incentive incentives inclusion inclusive incoming incomplete incorporate ' +
      'incorrect increasingly incredible incurred independently indexes indianapolis indians indicating indication ' +
      'indicator indie indigenous indirect individually induced infants infected infections infinite inflation ' +
      'influenced inform informal informational informative infrared inherited initially initiated injection injured ' +
      'inkjet inline innocent innovations inns inputs inquiries ins insights inspector inspiration inspired ' +
      'installing instances instantly instructional instrumental insured intake integral integrate intense intensity ' +
      'intensive intent intention interact interactions interfaces interim interstate interval intervention intro ' +
      'introduces introducing invalid invasion invention invest investigate investigations investigator invisible ' +
      'invitation invite invoice involve ion ipaq irc irs islam islamic isle isolated isolation isp israeli ist ' +
      'italiano italic itunes ivory jackets jacksonville jacob jaguar jail jake jam jamaica jamie janet jar jeans ' +
      'jeep jefferson jeffrey jelsoft jeremy jerusalem jesse jews jill joan joel joining joke josh joshua journalism ' +
      'journalists jpeg jpg juan judges judicial judy juice julia julie junction jungle junk jury justin juvenile ' +
      'jvc kai karaoke karl karma kathy katie katrina kay kazakhstan kde kelkoo kennedy kenneth keyboards kidney ' +
      'kijiji killer killing kills kilometers kingston kissing kitty klein knee knife knight knights knives know''d ' +
      'kodak kuwait laboratories lace lamb lambda lamps lancaster landing lang lanka lap largely lasting latex ' +
      'latinas latino latitude latvia lauderdale laugh launches laundry lauren lawn lawsuit layers lean leasing ' +
      'lebanon lectures leeds legally legends legislature legitimate lemon len lender lenders lending lenses leo ' +
      'leonard leonato''s leone leslie letting levitra lexington lexmark li''s liabilities liable licence licenses ' +
      'licking life''s lightning lightweight liked likes lil limitation lindsay linking lion lions lip lips lit lite ' +
      'literacy literally lithuania litigation liv''d liver liverpool livesex livestock lloyd loads lobby loc locale ' +
      'locally locator locked locks logging logical logistics logitech logs lokhov''s lonely look''d lookup loose ' +
      'lopez lord''s losing lottery lotus loud louisville lover lovers loves loving lows lucas lucia lucy luggage ' +
      'luis luke lung luther luxembourg lycos lying lynn lyric macedonia macintosh macro macromedia madagascar ' +
      'madonna madrid mag magnet magnitude mailed mailto mainland mainstream maintains makeup males malta mandatory ' +
      'manhattan manitoba manor manuals manufacture manufactured maple marble marcus mardi margin marilyn marina ' +
      'mario marion maritime marker markers marriott mart martha martial mas mask mason mastercard masturbating mat ' +
      'matched mate maternity mathematical mauritius mazda mba mcdonald meals meaningful meanwhile measuring ' +
      'mechanics medal median medicaid medicare medications medicines medieval meditation mediterranean meetup mega ' +
      'melissa mem membrane memo memphis ment menus mercedes mercy mere merely merit merry mesa mess messaging ' +
      'metadata metallica metals meters methodology metric metropolitan mice michelle microphone microwave midi ' +
      'midlands midnight midwest mighty migration mil milan mild millennium mills milton minds mineral minerals ' +
      'miniature minimal minimize ministers ministries minneapolis minolta mins minus mirrors missions mistake ' +
      'mistakes mistress mitchell mitsubishi mixing mixture mlb mls mobiles mobility modelling moderate moderators ' +
      'modification modifications modular moisture moment''s moments moms monaco monetary monica monkey mono monroe ' +
      'monte montgomery montreal mood moreover morning''s morocco morris mortality moscow motel motels mothers ' +
      'motivation mounted mounting mov''d movements mozambique mozilla mrs msg msgid msgstr murphy murray museums ' +
      'musicians muslim muslims myanmar myers myspace nail nails nam namely namibia nano narrative nascar nasdaq ' +
      'nasty nat nathan naturally naturals naughty nav naval ncaa ne''s necklace negotiations neighbors neil neo ' +
      'nepal nerve nervous netscape neutral nevertheless newbie newcastle newer newport newton nhl nhs nicaragua ' +
      'nicholas nickname nicole nigeria nightlife nike nipple nissan noble nodes nonprofit noon norfolk norman ' +
      'northeast norton norwegian nose notifications notified notion nottingham novels nski''s nudist nuke numerical ' +
      'nursery nurses nut nutritional nuts nya''s nyc nylon oakland oasis obituaries obj obligations observation ' +
      'observe observer obtaining occasion occasional occasionally occasions occupational occupied oclc odd oem ' +
      'offense offensive offerings officially offshore oils olive oliver olivia''s olympic olympics olympus omaha ' +
      'omega onion ons ooo oops operates opposed opposite opposition opt optics optimal orchestra ordinance organ ' +
      'organizational organize organizer organizing oriental origins oscar ottawa ought outer outline outlined ' +
      'outreach outsourcing oval oven overcome overhead oxygen pac pace packed packets packing packs pads painted ' +
      'paintings pairs pal palestinian palmer pamela panama panels panic panties pantyhose paperbacks parade ' +
      'parenting parish parker parliamentary partially participant participated particle particles partition ' +
      'partnerships passage passengers passes passive passport paste patents pathology paths patio patricia patrol ' +
      'paul''s payable payroll pays peaceful peeing penalties pendant pending peninsula penn penny pentium peoples ' +
      'pepper perceived perception perfectly performances perfume periodic periodically peripherals permissions ' +
      'permits perry personality personalized perspectives perth peru pest pete petersburg petition petroleum ' +
      'pharmaceutical pharmaceuticals pharmacies pharmacology phd phi phillips photograph photographer photographers ' +
      'photographic photoshop phpbb phrases phys physically physiology pichunter picked pickup pie pierre pig ping ' +
      'pins pirates piss pissing pit pitch pixel pixels placing plains plaintiff planes planets planner play''d ' +
      'playboy playlist plc pleas''d pleasant plugin plugins plumbing plymouth pmc podcast poem poet pointed pointer ' +
      'pointing pokemon polar pole politicians polo poly polyphonic pond pools pope populations por porcelain ' +
      'porsche porter portrait portuguese pos posing possession possibilities postcards postings potato potentially ' +
      'powder powell powerpoint ppc practitioners prague prairie praise pray preceding precious precipitation ' +
      'precise predicted prediction preference prefix premiere premises prep preparing prerequisite prescribed ' +
      'presenting preservation preserve presidential preventing previews priest princeton priorities prisoners ' +
      'prizes probe proc proceed proceeding proceeds processors procurement producers produces productive profession ' +
      'programmer projected projection projector projectors prominent promis''d promised promises promo prompt ' +
      'proportion proprietary pros prospect prospective prospects prostores prot protecting protective protest ' +
      'protocols proved providence provincial proxy psychological pts pty publicly pubs pulled pumps punch ' +
      'punishment punk puppy pursue pushed puts puzzles qatar qualification qualifications qualify quantitative ' +
      'quantities quantum quarters queen''s queens queensland queequeg''s questionnaire queue quit quiz quizzes ' +
      'quotations quoted rabbit races rachel racial racks radical radius raid railroad railway rainbow raleigh rally ' +
      'ralph ranch rand randy ranges ranging ranked rankings ranks rap rapidly rapids rarely rat rational rats ' +
      'raymond rca reaches reaching reactions readily readings realistic realized realtors realty reasonably rebate ' +
      'rebecca rebel rec recall receiv''d receives receptor recipient recipients recommends reconstruction recorders ' +
      'recordings recover recreational recruiting recycling redeem reduces reed reef reel referral referring refers ' +
      'refinance refine reflected reflection reflects reforms refugees refurbished refuse refused regarded reggae ' +
      'regime registrar regulated rehab reject rejected relate relatives relax relay relevance reload relocation ' +
      'rely remained remarkable remarks remedy remembered reminder remix removing renaissance renew renewal reno ' +
      'repairs repeated replica replied repository representations representing reprints reproduced republicans ' +
      'reputation requesting requiring reseller reset resistant resolutions resolve resolved respiratory responded ' +
      'respondent respondents responding restoration restore restriction resulted retailer retailers retain retained ' +
      'retention retired retreat retrieve retrieved retro return''d returning reunion reuters rev reveal reveals ' +
      'revenge reviewing revolutionary reward rewards reynolds rfc rhythm ribbon rica richardson rid rider rides rim ' +
      'rio rip ripe rivers riverside rna robin robinson robust rochester rocket rocks rocky rogers roller rolls ' +
      'romania rome''s ronald roommate roots rope roster rotation rough roughly roulette routers routes routine ' +
      'routing rover rows roy royalty rpg rrp ruby rug rugs ruling runner ruth sacred saddam safely sage sailing ' +
      'saints sake salad salem salmon salon salvador samoa sampling sandra sandwich sandy sans sao sap sara ' +
      'saskatchewan satin satisfactory satisfy saturn sauce savannah saver saves scales scanner scanners scanning ' +
      'scenario scenarios scheduling schema schemes scholars scholarships scientist scored scoring scotia scratch ' +
      'screens screensaver screensavers screenshot screenshots screw scripting scroll scsi scuba sculpture seafood ' +
      'searched seasonal seasons seating secured seeds seeks seem''d sees segments selecting selections sells ' +
      'semiconductor sender sends seniors sensitivity sensors seo separated separately separation sept sequences ser ' +
      'settle settled seventh shade shadows shaft shake shakespeare shame shanghai shaped shapes shareholders sharon ' +
      'shaw shed sheep sheer sheffield shelf shelter shemales shepherd''s shield shipment shopzilla shore shortcuts ' +
      'shortly shoulder shouldn''t show''d showcase showers shut shuttle sie sig sigma significance signing signup ' +
      'silence silicon silly sim similarly sims simultaneously sing singer singing sink sister''s sisters situated ' +
      'sixth skiing skilled skins skirt sku skype slave sleeping sleeve slides slideshow slight slim slope slots ' +
      'slovakia slovenia slut sluts smell snake snap snapshot soap soc societies sociology socks sodium sofa sol ' +
      'solaris soldier soldier''s solely solomon solved solving soma somebody somehow somerset sonic soonest ' +
      'sophisticated sought soul''s soundtrack soup southeast soviet sox span spare spatial speaks spears spec ' +
      'specialized specifics specifies spectacular speeches speeds spell spelling spencer spice spider spirits ' +
      'spirituality spoke spoken sponsorship spotlight spots spouse springfield sprint squad squirting ssl stack ' +
      'stadium staffing stages stakeholders stamp standings stanford stanley starring starsmerchant starter startup ' +
      'stat statewide statute statutes statutory stayed staying std ste steady steam steerforth''s steering stem ' +
      'stevens sticker stickers sticks stockings stolen stomach stones stood stopping stops str strain strand strap ' +
      'streaming streams strengthen strengths stretch strict strictly strings stroke stronger struck structured ' +
      'struggle stuart stubb''s stuck stud studying stunning stylish stylus subcommittee subdivision sublimedirectory ' +
      'submissions submitting subscriber subscribers subsequently subsidiary substantially substitute succeed ' +
      'sucking sucks sudan sudden suddenly sue suffer suffered suffering suggestion suicide suits sullivan summer''s ' +
      'sunglasses sunny sunrise sunset sunshine superb supervision supervisor supporters suppose sur surely surf ' +
      'surfaces surfing surgical surname surplus surprised surrey surround surveillance survive suse suspect ' +
      'suspended sussex sustainability sustained suzuki swap swim swingers switches switching sword symantec ' +
      'symphony symposium sync syndicate syndication synopsis synthesis synthetic syria sys systematic tablet ' +
      'tablets tackle tagged tail tale tales talked tan tanks tanzania tap tapes tar targeted tattoo taxation taxi ' +
      'tba tcp tears technician techno technological ted tee teenage teeth telephony temp temperatures tenant tender ' +
      'tension tent termination terrace terrible territories terror terrorist terrorists testament testimony tex ' +
      'textbook textile texts texture tft tgp thanksgiving thats theaters thee thehun theology theorem theoretical ' +
      'theories therapeutic thereby thereof thesaurus thesis they''ve thickness thinks thirty thomson thong ' +
      'thoroughly thou threaded threatened threats threesome threshold throws thru thumb thumbnails thumbs ' +
      'thumbzilla thunder thy tide tied tier ties tigers tile timber time''s timeline timely timer timing timothy tin ' +
      'tire tired tires tit titanium titans titten tobago todd toilet tolerance tommy ton toner tongue tons toolbar ' +
      'toolbox topless tops torture totals touch''d tournaments towers township toxic trace trackbacks tracked ' +
      'tracker trades traditions trails trainer trains tramadol trance transcript transcription transexual ' +
      'transexuales transferred transfers transform transformation translate translated translations transmitted ' +
      'transparent transsexual trap trash travelers traveling travesti tray treasure treasurer treasury treating ' +
      'treatments treaty trek treo tri triangle tribal tribe tribes tribune tribute trick tricks tries trigger trim ' +
      'trinidad trinity trio triple trivia troubleshooting troy trunk trustees tub tubes tucson tuition tumor tune ' +
      'tunes tuning tunisia tunnel turbo turkish turner twelve twinks twins twist twisted tyler typing uganda ugly ' +
      'ultimately una unavailable uncertainty uncle uncle''s undefined underlying understood undertaken underwear une ' +
      'unemployment unexpected unified unions unity univ unlikely unsigned untitled unto unusual updating upgrades ' +
      'uploaded upskirts urgent uruguay usgs utilization utils uzbekistan vacancies vaccine val validation valium ' +
      'valuation valued valve variation variations varied vast vegetable vegetables velocity venezuela venice venues ' +
      'ver verde verification verified verizon vernon verse vessel vessels veteran veterans veterinary vibrator ' +
      'vibrators vic victim victor victorian vid vienna viewer viewpicture vii viii villages villas vincent ' +
      'violations violent vip virtually viruses visibility vitamins vlovna''s vocabulary vocal vocals vocational ' +
      'voices volkswagen volleyball volt volumes voluntary volvo voted voters voyeurweb vpn vulnerability vulnerable ' +
      'wage wages wal walked walks wallace walter wang wanna wanting warming warner warnings warrant warranties ' +
      'warrior wash washing wasn''t watched watson watt watts wav waves wax we''re we''ve weapon wearing webcams ' +
      'weblogs webmasters webshots webster weddings weekends weights weird wellington wellness welsh whats wheat ' +
      'wherever whilst wichita wicked wickfield''s wider widescreen wifi wilderness winds windsor wines winston ' +
      'winter''s wired wishes witch withdrawal witnesses wizard women''s wondering wool wordpress workforce worldcat ' +
      'worlds worldsex worn worried worthy wrap wrapping wrestling xanax xhtml xnxx yamaha yea yorkshire younger yrs ' +
      'zambia zdnet zen zimbabwe zones zoning zoo zoophilia zope zshops zus '),
    (Cost: 68; Words:
      'aaliyah abbey abbreviations aberdeen abide abnormal aboard abraham absorption abt abu abundance abundant ' +
      'abus''d abused abusive acad accelerate accelerated acceleration accelerator accent accents accession ' +
      'accidental accompany accompanying accomplish accomplishments accord accountable accountant accountants ' +
      'accounted accumulated accumulation acdbline achievements acknowledged acm acne acquiring acquisitions acrylic ' +
      'acs acted activate activism activist activists acura adapt adaptation adaptive adaptor adaptors addison ' +
      'adequately adhesive adjusting administer adolescent adolescents adopting adrian adsl adv advancement advent ' +
      'advert advertised adverts adviser advisers advising advisories advisors advocates adware aerosmith affair ' +
      'affinity affirmative afghan afterwards agp aguilera aide aided airborne aires airfares airplane airways ajax ' +
      'akron ala alarms albanian alcatel alcoholic ale alexander''s alexandria alfa alicia aliens align aligned alike ' +
      'alison alito alkaline allah allan alle allegations allegedly allergies alley allies allison allowance alloy ' +
      'ally alma almanac alongside alot aloud alphabet alphabetically alright als altered alternatively altitude ' +
      'altogether aluminium alzheimer amateurs amaz''d ambassador ambient ambitious ambulance americana amnesty amos ' +
      'ample amplifiers amps amusement analyse analytics analyzed analyzer analyzing ancestors ancestry anchorage ' +
      'andorra andre ang angela angelina angles angola anguilla animations anita ankle annie annotated annoying ansi ' +
      'ant antarctica antennas anthology anthropology antibiotics antibodies antibody antigen antilles apc aperture ' +
      'apex aphrodite apnic apo apollo apparatus appealing appearances appellant appetite apples applet appoint ' +
      'apprentice approached approaching appropriately appropriation appropriations approximation aps apt aquarium ' +
      'aquatic arbitration arbor archaeological archaeology architectures args argues arises ark armor aromatherapy ' +
      'arrays arrivals arrives arriving arrows ars arsenal artery artifacts aruba asa asbestos ascending ashanti ' +
      'ashland ashlee asleep asn aspen assay assembled assemblies assert asses assistants assisting assists assoc ' +
      'assorted assured ast asterisk aston astrology asus asylum ata atari ate athlete athlon atkins atmospheric ' +
      'atoms atp att attacked attendees attic attracted attributed atv atx auburn audiences audioslave audiovox ' +
      'auditing auditor auditorium auditors audits auf augusta aunt aussie austrian auth authoring authorised ' +
      'authorize autism autobiography automobiles autonomous aux auxiliary avail avalon avec averages avery avid ' +
      'avoided avoiding avon avril awaiting awake awful azerbaijan babylon bach backing backpack backs backward ' +
      'backwards backyard bacon bacterial badge badly baghdad bail bake baked bakery baking balances balancing ' +
      'balcony bald baldwin ballard ballet balloons ballot ballroom bamboo banana bangalore banker banned banquet ' +
      'barbecue barber barbie barbuda barcode bargaining bark barn baron barrett bart barton basename bash bates ' +
      'baths baton bats battles bauer bbq bbs beacon bead beaded beard bearings beastality beaten beating ' +
      'beautifully beavers beck becker bedford bees beetle beginner beginners behave behaviors beige beings belfast ' +
      'belgian believing bella belle bells belmont belonging beloved belts benchmark benchmarks beneficiaries ' +
      'beneficiary benin benq benson bent bentley berkshire beside bestselling bets beware bhutan biblical ' +
      'bibliographic bibtex bicycles bidders biker biking bilateral bilingual billed billions binoculars bins ' +
      'biochemistry biodiversity biomedical biotech birthdays births bisexual bissau bite bitter bizjournals blacks ' +
      'bladder blades blah blake blanket blankets bldg bleeding bless blessing blinds blink bliss blk blocked ' +
      'blocker blocking bloglines blogroll blogthis blond blondes bloody bloom bloomington blowing blown bluff blunt ' +
      'bnet boarding boating boc boca boeing boise bollywood bolt bolton bolts bombing bombs bonnie bonuses booked ' +
      'booklet bookshop booster bore bored borne borrow borrower borrowing bosch bot botanical bother bounce bounds ' +
      'bouquet bout boutique bowie bowls boxed boxer boyd boyfriend bracket brackets brady brains brakes branded ' +
      'branding bras brasil braun brave breach breakfasts breakthrough breathe breeze brenda brent brett briefs ' +
      'brigade brightness brittany broader brochures brokerage bronx brook brooke brunei bruno brushes brutal bryant ' +
      'bsd bst bucket bucks bud budapest buddha buddhism buddhist buddies budgets buena buenos buffet buffy bufing ' +
      'buick bulb bulbs bulls bump bumper bundles bunny burial burke burkina burlington burma burned burners burnt ' +
      'burst burundi buses bust buys bypass byron cabins cadillac caicos cairo cakes calculating calculus caledonia ' +
      'caller calories calvin camden cameltoe cameroon campuses canadians canberra cancelled cancun cane cannon ' +
      'canoe canopy cans canterbury canton capita capitalism capri capsule capsules caption captures capulet''s carat ' +
      'caravan carb carcinoma cardiac cardinal cardinals cardiovascular cares carlisle carlo carlson carlton carmel ' +
      'carmen carnegie caroline carolyn carpenter carr carriage carrie carson carts carved cas casa cascade casey ' +
      'castro casualty catalyst catching cathedral cathy cbc ccd cctv cdc cdn cdna cdr cease celeb celebrated ' +
      'celebrating celebrations celebrex celebs cement centered ceramics cerebral cern cert certifications ces cest ' +
      'cha chairperson challenged champagne chancellor chandler chang chang''d changelog chapman characterization ' +
      'characterized charcoal chargers charging charitable charities charming charms charset chartered charters ' +
      'chassis che cheating checker cheer cheerleader cheerleaders chemotherapy cheney cherokee cheryl cheshire ' +
      'chevy chf chic chief''s chiefs childcare chili chill chin chiropractic chloride cho choir chooses chopped ' +
      'chords christchurch christi chromosome chronological churchill cigar cindy cingular cio cir circa circus cis ' +
      'citing citrus civilians civilization claimant claiming clamp clara clare clarification clarify clarkson clash ' +
      'classrooms clauses clayton cleaned cleanliness cleanup cleared clearing clearwater clerical clever clic cliff ' +
      'clifford clifton climb clin clipart clit cloning closes closet clr clue clusters clutch clutter cmd cmp ' +
      'coated coating coatings coats cobra coca cocaine cocktail cocoa coconut coded coefficient coefficients ' +
      'coherent coil coke cola coldfusion coli coll collateral colleague collectible collectively collectors ' +
      'collegiate collision cologne colon colonel colony colorful coloring coloured columnist combustion commenced ' +
      'commencement commented commercials commissioned commissioners commissions commitments commits commodities ' +
      'communicating communist como comoros compares compartment compass compassion compelling competence competent ' +
      'competitor compilations compiling complain complainant complementary complexes complimentary composers ' +
      'compressor comprised comprises comprising compromise compulsory computation compute computed computerworld ' +
      'concentrate concentrated conception conceptual concise conclude concludes concord concurrent condensed ' +
      'conditional conditioned conditioner condos conductor cone conf confidentiality configurations configuring ' +
      'confined conform confusing congestion congregation connects conrad conscience conscious conservatives ' +
      'considerably consisted consistency consolidate constants constraint constructive constructor construed ' +
      'consultations consumables consumed consuming cont contacting contaminated contamination contexts continent ' +
      'continually continuation continuity continuously contour contracted contractual contributes contributor ' +
      'controversial controversy conveniently convergence conversations conversions converters convertible ' +
      'converting converts convey convicted conviction convince convinced conway cooked cooker cookware coolpix ' +
      'coordinated coordinating cop cope copenhagen copier cops cor cork corners coronary corpus corrected ' +
      'correspond correspondent corresponds corridor corrosion corrupt cosmic cosponsors costly cote cottages couch ' +
      'cough councillor councils counselling counselor counted countless countryside coupe coupling courtyard cousin ' +
      'cove covenant coventry cowboys cows cpa crab cracks cradle crafted craigslist crane craps crashes crawford ' +
      'crc creampie creations creature creatures credentials credibility credited creditors creed crescent crest ' +
      'crib cried criminals crimson crisp criterion critic critically critique croatian crossed crossword crow ' +
      'crowded crown''d crt crude cruel cruiser cruising crush crying crystals csi ctr ctrl cuban cubic cubs cue ' +
      'culinary cumberland cunningham cunt cupid''s cur curb curl currencies currents curry curse cursor curtain ' +
      'curtains curtis curves cushion customise customised customization cutie cutter cygwin cylinders cymbeline''s ' +
      'cynthia daemon daewoo daisy dame dana dancer dancers dances dangers danielle daniels darling darren dashboard ' +
      'dat datasheet daughters davies dawson daylight daytime daytona dba dcr deadlines deadly deaf dealt debates ' +
      'debbie debit deborah debris debts debugging debuginfo decay deceased decides deciding decimal decks declare ' +
      'declined deco decorated decoration decorations decreases decreasing decree dedication deductible deduction ' +
      'dee deed deeds defaults defeated defect defective defendants defender defending defensive deferred deficiency ' +
      'definite definitive deg degradation dei delegate delegates delegation deleting deletion deli delicate delight ' +
      'delighted delightful deliver''d deliveries della delphi demanded demanding demographic demographics demon ' +
      'demonstrates demonstrating demonstrations demos denial denim denise denote denotes dense dentist dentistry ' +
      'dentists depart departmental dependence dependencies dependency deploy deployed deposited deposition ' +
      'deprecated depreciation depressed derek derivative derivatives derive desc descending descent descriptive ' +
      'deserv''d deserves designate designation desirable desires desks dessert desserts destiny destructive det ' +
      'detached detailing detective detectors detention deutschland develops deviantart deviation devils dew dewey ' +
      'dhcp dia diabetic diagnosed diagnostics diagrams diaper diaries diazepam dice dickinson dictionaries didnt ' +
      'didrex diets differentiation differently diffs diffusion digg digits dignity dim din dinar dinosaur dioxide ' +
      'dip diplomatic directing directv disappear disappeared disappointed disasters disciplinary disciplines ' +
      'disclose disclosed discography discontinued discourse discoveries discovering discreet discrepancies discrete ' +
      'dishwasher dismissed dispatch displacement disposable disposition disputes dissemination dissertation ' +
      'dissolved distances distant distinctive distinguish distortion distress distributing disturbing dividend ' +
      'dividends dixon djibouti djs dll dlp dmx dock docket doctoral doctrine doi dolby dolphin dolphins dome ' +
      'dominated domination dominica domino donated donors doo doom dorothy dorset dosage doses dots doubles dove ' +
      'dover dow downs downstream doyle dozens drafting dragons drainage drake dramatically drawer draws dreamcast ' +
      'dreamweaver dressed dressing drift drilling drm dropping drought drove drown''d dryer drying dsc dsp dst dts ' +
      'dub dubai ducks dues duff dui dull dumb dummies dummy dundee dunn duplex duplicate duplication durability dvi ' +
      'dvr dwelling dye dylan dynasty dysfunction eager earliest earning earth''s easiest eaten ecards economical ' +
      'economically economies economist ecosystem ecosystems eden edgar edison editorials edits edu educate educated ' +
      'educator edwin een eff efficacy ego eighth ein einstein elaborate elaine elastic elbow elect elective ' +
      'electoral electro electronically elegance elephant elevated elevator eleven elf eli eliminated eliminating ' +
      'elimination elk elliot elliott elsevier emacs emailed embrace embroidered embroidery emerald emerge emerged ' +
      'emergence emergencies emerson emi emotion emperor emphasize empirical employ employing ems enacted enb ' +
      'encarta enclosed enclosure encoded encore encountered encounters encourages encrypted endangered endless ' +
      'endorse endorsed endorsement endowment energies enforce engaging engineered enhancements enhancing enjoyable ' +
      'enjoyment enjoys enlarged enom enroll ensemble enters enthusiasm enthusiast enthusiasts entrepreneurs ' +
      'entrepreneurship envelopes environ environmentally enya enzymes eos epidemiology eps equals equatorial ' +
      'equilibrium equip erie erik erin eritrea ernest erosion erotica erotik err esl esp espresso esta establishes ' +
      'establishments esteem esther estimating estimation eternity ethnicity etiquette eureka europa evaluations ' +
      'evan evanescence everett evergreen evite evolutionary evolved evolving examinations examiner examines ' +
      'examining exc exceeded exceeding exceeds excerpts excite excitement exclusion exec executable executing ' +
      'exeter existed exodus expands expectation expecting expects expedia expedition experiencing expiration expire ' +
      'expired explaining explanations exploit exploitation exploited explored explores explosion explosive ' +
      'exporters expose expressing expressly exquisite extensively extracted extracts fabrication fabrics facials ' +
      'fade fairfax fairfield fairmont fairness fairs faithful falcon falkland fare fares fargo fascinating ' +
      'fashioned faso fathers fatigue fatty fave favorable favour faxes fears feasibility feasible feast feat ' +
      'feather fedex fedora feeder felix fellows femdom feminist fencing fender feof ferguson fernando ferrari ' +
      'fertility fest ffl fgets fiat fibers fibre fidelity fiesta fifa fifteen fights figured figurines filesize ' +
      'filings filme filmography fin finals financially financials findarticles fines finishes fioricet firearms ' +
      'fireplace firewalls firewire fireworks firing firmly firmware fischer fishery fittings fitzgerald fixing ' +
      'flames flashers flats flavor fleece fletcher flew flex flies flint flooding flora flour flowing fluctuations ' +
      'fluids fluorescent flush flute flyer flyers focal foil follow''d followup fond fools footer footnote forbes ' +
      'forbidden forcing forecasting foreclosure foreclosures forensic forex forge forgive forks formally formatted ' +
      'formulas formulation forthcoming fortunately forwarded forwarding fossil fought foul founding fra fragment ' +
      'fragments framing franc frances frankfurt frankly franz fraser freak freeman freestyle freeze freezer ' +
      'freezing frequencies freshman freshwater fresno fridge fried friedman fringe frontpage frost frustrated ' +
      'frustration fry fuels fuji fulfill fuller fulton functioning fundamentals funky fury fuzzy gabon gabriel ' +
      'gadget gag gage gail gaining gal galaxies gale gallon gals gambia gamble gameboy gameplay gamers gaps garcia ' +
      'gardner garland garlic garment garmin garnet garrett gases gasoline gays gaza geforce gem gemini gems ' +
      'generalized generates generators generous gentleman gentleman''s gentlemen gently genus geoff geology ' +
      'geometric george''s georgetown ger gerald getaway getty ghetto gia gibraltar gifted gig gigs gilbert gill gina ' +
      'ginger glamour globalization globally gloria glorious gloss gloucester glove glow glu glucose glue gmc goa ' +
      'goat goddess godsmack goo goodbye goodies goodman goodness goose gop gorillaz gossip gov govern governed ' +
      'governors govt gprs grace''s grad graded gradient grading gradually graduated grains gram grams gran ' +
      'grandchildren grandfather grandma grandmother granite granny granting grape grasp grateful gravel graves ' +
      'greene greenhouse greenland greens greensboro greenville greenwich greenwood grenada grief griffin grooming ' +
      'groove grounded groundwater grows gta gtk guadeloupe guards gucci guiana guideline guiding guilt gum guru ' +
      'guyana gwen gymnastics gzip habit habitats habits hackers hacking hacks haha hal halifax halls halo hamas ' +
      'hamburg hammond han hancock handbag handful handicap handjobs handler handmade handset handsome hang''d hank ' +
      'hannah hanover hansen hanson happily harassment hardback hardwood hardy harley harmful harness harsh hash ' +
      'hassle hastings hatch hated hath hatred haunted hay hayes hdd headache headings headsets heal heated heater ' +
      'heaters heath heavenly heck hector''s hedge heel heels helicopter helmet helmets helper helsinki hen hendrix ' +
      'hepatitis herb herbert herman herpes herzegovina hesitate het hewitt hex hiding hifi highbeam highlands ' +
      'highlighted highways hike hilarious hilary hindi hint historically histories hitler hitting hmm hobart hoc ' +
      'hoffman hogtied holden holistic hollow holocaust holt homeless homemade homeowner homeowners homer hometown ' +
      'homo homosexual honestly honeymoon honorable honored honour honours hooked hooks hoover hoped horizons ' +
      'horoscope horoscopes horrible hostel hostels hostile hotline hotwire housewives hpa hsn hubs hud hugo huh ' +
      'humanitarian humble humiliation hummer humour hunger hungry hunks hunters huntington huntsville hurricanes ' +
      'hurry hussein hut hyatt hyde hydraulic hydro hygiene hyperlink hypertension hypothetical hyundai ibid icann ' +
      'ich ideally identities idiot idle idol ids ies ietf ign ignition ignorance ignoring iis ile illusion ' +
      'illustrate illustrates illustrator imac imagery imc imdb imf immigrant immigrants immunity immunology imp ' +
      'impaired impairment implementations implements implicit imply importantly impose impressions imprint improves ' +
      'impulse inability inaccuracies inactive inadequate inbox incidence incidents incl inconsistent incorporates ' +
      'incorporating incorporation incredibly incubus ind indexing indications indices indigo indirectly indonesian ' +
      'induction inequality inevitable inexpensive inf infantry infectious infinity inflammatory influences ' +
      'influential influenza informatics infringement ingredient inhabitants inherent inheritance inhibition ' +
      'inhibitor inhibitors init initiate initiation inland inlet inquire insane insect insects inserted inserting ' +
      'insertion inserts inspect inspections inspectors inspirational inspire inspiring inst installations installer ' +
      'institutes instructors instrumentation insufficient insulation insulin insure insurer intact integrating ' +
      'intend intends intentions interchange interdisciplinary interfere interference intern internally ' +
      'internationally internship internships interoperability interpret interpreted interpreter interrupt ' +
      'intersection intervals interventions interviewed intimate intl intranet introductions introductory intrusion ' +
      'intuitive invasive invented inventor inverse invested investigated investigating investigators invision ' +
      'invitations invites ios ips ira iranian iraqis iris irrelevant irrigation irvine irving isa isaac isdn isis ' +
      'isles isps iss issn issuance issuing istanbul isuzu italia italicized itinerary ivan ive ivoire ivy jackie ' +
      'jacobs jacques jacuzzi jade jakarta jasper jedi jelly jen jenkins jenna jenny jensen jerome jerseys jets ' +
      'jewel jigsaw jimi joey johannesburg johns johnston joins jointly joints journalist jovi joyce jsp judged ' +
      'judgement judging judiciary judith juicy julian jumbo jumped jumper jumping jupiter jurisdictions ' +
      'justification justified justify kaiser kane kaplan katherine kathleen kazaa kbps keen keeper keller kelley ' +
      'kenny keno kensington kenwood kerala keynote khan khz kia kicked kicking kicks kimberly kinase kinda ' +
      'kindergarten kindly kinky kiribati kirk kitts knees knit knitting knob knock knowledgeable knowledgestorm ' +
      'knox knoxville konica korn kosovo kruger kumar kung kurt kvm kyle kyocera kyoto kyrgyzstan labeled labeling ' +
      'labrador lacking lacks lacrosse ladder laden ladyboy lafayette laguna lam lancashire lance landed landfill ' +
      'landlord landmark landscapes landscaping lanes lansing laos laserjet lately lateral laughed laughing laughter ' +
      'launching laurel laurent laurie lavender lavigne laying layouts lazy ldap lea leagues leak leap learner ' +
      'learners leases lecturer legendary lego leicester leigh lemma lendingtree lengths leon lesbianas lesotho ' +
      'lesser lett leu leukemia lever leverage levy lexus liaison libdevel liberals liberation liberia liberties ' +
      'librarian libs libya licensee lick lid liechtenstein lieu lieutenant lifecycle lifelong lifestyles lifted ' +
      'lifting lifts lightbox lighter lighthouse lightly likelihood likewise lily lim lima lime limiting limo ' +
      'limousine lin lined linen linens liner linguistic linguistics lining linkage linksys lion''s lipitor liquor ' +
      'lisbon lisp listened listener listeners lister listmania listprice literal lithium litter liu livejournal ' +
      'lively liz llp localities localization locals locker locking lodges logan lohan lolita lon lone longest ' +
      'longitude looksmart loops lords lori loses lotion lou louise lowe lowell lowering loyal loyalty lumber lunar ' +
      'lutheran luxurious lynch lynx lyon lys macau macdonald mack macros madden madness mae maggie magical ' +
      'magnesium magnets magnificent mai maid maiden mailbox mailman mails maintainer majestic majesty majesty''s ' +
      'majors makefile malaria malawi malcolm maldives mali malls malpractice mama mambo mammals manages mandate ' +
      'mania manifest manila manipulation mankind mann manning mansfield mansion manually manuel manufactures ' +
      'manuscript mapped mapquest marathon marco marginal margins mariah mariana marijuana marines marino marital ' +
      'marking markup marley marriages marry marsh martinez martinique marty marvel marvin masks masses masterbating ' +
      'masterbation masturbation maternal maths mating mats matthews mattress maturity maui maurice mauritania maxim ' +
      'maximize maxwell maya mayer mayo mbps mccarthy mcgraw meadow meadows meanings meantime mechanic medals ' +
      'mediated mediation mediawiki meg megan megapixel mel melody memberships memoirs memorable memorandum mentally ' +
      'mentor mentoring mercer merge merged merger meridia meridian merits mesothelioma metabolic metallic methodist ' +
      'methyl metres metrics meyer mfg mgmt mia mib mic michel michele mickey microbiology micronesia microphones ' +
      'microsystems middlesex middot midland midst midway miguel milano mileage milfseeker mime minded mines ' +
      'miniatures minorities minors miracle mis misleading misplace missile mist mitigation mixer mixes mmc mms mob ' +
      'mock modems modest modifying mods moines mol mold moldova molecule molecules molly momentum mongolia ' +
      'monitored monk monkeys monopoly monsters montenegro monterey montserrat monument moody moose morality ' +
      'morrison morton mos mosaic moses moss motherboard motherboards motions motivated motorcycles motoring ' +
      'motorsports mounts mov movable movers mozart mpegs mpg mps mrna msa msc msdn msi msie msrp mst mtv mud ' +
      'mudvayne mug mugs muhammad multicast multiplayer mum mumbai munich municipalities municipality murdstone''s ' +
      'mus muscles mushroom musician musings mustang mustn''t mutant mutation mutations mutually muze mvp myrtle ' +
      'mysimon mysteries mysterious mystic myth mythology myths namespace naming nan napa naples napoleon napster ' +
      'narnia nas nash natalie nationality nationally nationals nato nauru navigator nay nazi nbc ncbi neal neat ' +
      'necessity necklaces nederland nederlands needing needle needles neglect negligence negotiate negotiated ' +
      'negotiating negotiation neighbor neighborhoods neighbourhood neighbours nelly neon neoplasms nero nes ness ' +
      'nest nested netbsd netgear nets neural neurons nevis newark newborn newfoundland newman newsgator newsgroup ' +
      'newsgroups newsroom newswire nextag nextel ngo ngos niagara nic nicely niche nickel nickelback niger nightly ' +
      'nightmare nih nikki nil nile nina ninja ninth nirvana nitrogen nixon noaa noah nobel noel noir noisy nominal ' +
      'nominated nomination nominations nominee nonetheless nonfiction nonlinear nonsense nordic norm northwestern ' +
      'norwich nos notable notably notation notch noting notorious notre notwithstanding noun novell novelty novice ' +
      'nowhere npr nsf ntsc nucleotide nucleus nudes nudity num numbered numeric nutrient nutrients nvidia nwt nyse ' +
      'oakley oaks obesity objection objectionable oblique obscure observatory observers observing obsolete ' +
      'obstacles occupancy occupations occurrence occurring oceania oceans och odor odyssey oecd offence offender ' +
      'offenders officer''s offspring olds ole olivia olympia oman omissions omitted omni oncology onset onsite ont ' +
      'opener openings operative opponent opponents oppose opposing ops optic optimize optimized optimum orbit ' +
      'orbitz orchard orchid organised organism organisms organizers organs orgasm orgies orion ornaments orthodox ' +
      'oscommerce oslo ostg ounce ounces ours outdated outerwear outfit outgoing outlets outlines outpatient outputs ' +
      'outs ovens overflow overlap oversight overstock overtime overwhelming owe owen owens owl owns oxide ozone ' +
      'packaged padded pagan pagina painful paintball painter paints pak palau pale palestine palestinians palo pam ' +
      'panda panorama panther panthers panty papa papua paradigm paragraphs paraguay param paramount parcel parental ' +
      'parked parkway parse parser pas pasadena paso passionate passwords pasta pastor patented pathway pathways ' +
      'patience patriot patriotic patriots patterson paula paulo pause pavement pavilion paxil payne pbs pcb pcmcia ' +
      'pcr pct peach peaks peanut pear pearls pearson peas pedal pedestrian pediatric pediatrics pedro peel peers ' +
      'peg peggy pencil pendants penetration penguin pens pensions pentagon pentax peppers peptide percentages ' +
      'percentile perceptions percussion perfection perform''d performer performers performs perfumes periodicals ' +
      'peripheral perkins permanently permitting persian persistent personalities pertaining pertinent peso ' +
      'pesticide pesticides peters peterson petite petitioner petrol petty peugeot pewter pga pgp pgsql phantom ' +
      'pharmacist phases phenomena phenomenon philippine phillip philosophical phosphate phuket physiological ' +
      'picking picnic pier pierce piercing pigs pike pile pillow pillows pilots pinnacle piper pipes pirate pitt pix ' +
      'pkg plaintiffs planetary planners plantation planted planting plaque plastics plated playa playback ' +
      'playground playoffs plea pledge plots plugs plump plush png pockets pod podcasts poets pogo pointers poison ' +
      'pol poles polished politically polling polyester polymer polynesia pontiac pony pooh poorly popup porch pork ' +
      'pornography pornstar portals portfolios portraits portsmouth pose posed poses positioned positioning ' +
      'positively possess possess''d postcard postcode postgraduate postgresql postscript potassium potatoes pots ' +
      'pouch poultry powerseller powershot ppm ppp practically practicing practitioner pradesh prayers precautions ' +
      'precisely predator predict predictions preferably prefers prejudice premature premiums prepaid preparations ' +
      'preparedness prepares prerequisites pres presario presbyterian preschool prescriptions presently preserved ' +
      'preserving presidency presidents presley pressed pressing pressures prestige prestigious preston presumably ' +
      'pretend prevalence prevented preventive prevents prey priam''s pricegrabber pricetool priests primer primitive ' +
      'principals principe printf prisoner privat privately privilege privileged privileges prix probable probation ' +
      'probes procedural prod prof professionally professions professors proficiency profitability profitable ' +
      'profound prog programmable programmed programmers progression prohibit prohibition projections proliferation ' +
      'prom promising promoted promoter promotes prompted promptly pronounced prop propaganda propagation propecia ' +
      'prophet proportional propose proposes proposition prosecution prosecutor prosperity prostate protector ' +
      'protects protests proton prototype proudly proves provinces proving provisional proximity prozac psa pseudo ' +
      'psi psychiatric psychiatry psychic ptr publicity puffy pulling pulls pulmonary pulp puma pumping pumpkin ' +
      'pupil puppies purchaser purdue purely purification purse pursuing pursuit pushing putative pvc pvt pyramid ' +
      'qaeda qld quad quake qualifying qualitative qualities quartet quartz questioned questioning qui quicktime ' +
      'quietly quilt quinn quota quotation quoting rabbi racer racism racist radeon radioactive radiology radios ' +
      'radisson rage raiders rails rainfall raises ramada rammstein ramp rancho randall randolph randomly ranger ' +
      'rangers rant rants rationale ratios raven rays razor razr rcs rcw rdf react reactor readable readiness reagan ' +
      'realise realm realtor reasoning rebates rebels reboot rebound rebounds rebuild recalls receipts receivers ' +
      'receptors rechargeable reciprocal recognise recognised recognizes recognizing reconciliation recovered ' +
      'recruit recruiters rectangular recurring recycled redemption redhat redhead redirect reds reductions ' +
      'redundant reebok referenced referrals refill refinancing refined reflecting reflections reflective refresh ' +
      'refrigerator refuge refugee refunds refusal reged regency regeneration regents regiment regina registering ' +
      'registers registrations regression regret regulate regulator regulators reid reign reimbursement reinforced ' +
      'rejection rel relates relaxation relaxed relaxing releasing reliance relied relies religions relying rem ' +
      'remainder remark remedies remembering remind reminded reminds remodeling remotely removable remover removes ' +
      'renal rename renault render rendered rendering renewable renewed renovation renowned renting repayment ' +
      'repealed repeatedly repeats replaces replacing replication reporters reprint reprinted reproduce reproductive ' +
      'researcher researching resellers reservoir residency residual residue residues resin resist resonance ' +
      'respected respects responds responsive restart restored restrict restructuring resumes resurrection ret ' +
      'retailing retaining retire retrieval retrieving reuse revealing revelation reversed reviewers revise ' +
      'revisions revival rex rfid rgb rhapsody rhetoric rhodes richards ricky riders ridiculous rifle rigid riley ' +
      'ripper rises rita ritual rival riviera rms roast robbie robbins roberto robertson robotics robots rodeo ' +
      'rodney rodriguez rods rogue roi roland rolex rolled roma romanian romans romeo roms roofing rookie roommates ' +
      'roosevelt rosa rotary rotating roth rotten rouge rounded rounds roundup routines royce rsa rub rude rue ' +
      'rugged ruins ruled rumors runners runtime russ rust rwanda saab sac sacrifice saddle sadly safer saga sagem ' +
      'sahara sail sailor salaries salisbury sally salons salsa salvation samantha samba sampler samurai sanctions ' +
      'sanctuary sandals sanders sandisk sands sang sanitation santiago sanyo sapphire sarasota sas sata satan ' +
      'satellites satisfying sauna savage sbc sbjct scaling scam scandal scanned scans scared scarf scarface scary ' +
      'scat scattered scattering scenery scenic scent sch schmidt schneider scholar scholarly schwartz scoop scooter ' +
      'scoreboard scottsdale scout scouts scrap scrapbook scrapbooking scream screaming screened screws scripture ' +
      'scrutiny sdk sdram seal''d seals seamless searchable sears seas sebastian seconded secondly secretariat ' +
      'secretaries secular securely securing sed sedan sediment seekers seemingly sega seized selective selector ' +
      'selects sem semantic semantics semiconductors sen senators senegal sensation senses sensible sensing sensory ' +
      'sentenced sentences sentinel seoul seq sequel sequential serbia serum servant servants serviced servicemagic ' +
      'servicing seth settlements severely severity sewage sewer sewing sexuality sexually seychelles sgh sgt shades ' +
      'shakira shallow shampoo shan''t shane shannon shaping shareholder shark sharks shawn she''d sheila shelby ' +
      'shells shelves shepherd sheraton sheriff sherman shields shifting shifts shine shining shiny shipments ' +
      'shirley shocked shooter shores shortage shortcut shorter shoulders shout shrimp shrink shuffle shutdown ' +
      'shutter shy sic sickness sid sided sidney sigh sights sightseeing signaling signatures silicone similarity ' +
      'simmons simpler simplicity simplified simplify simpsons simulated simulations simulator simultaneous ' +
      'sincerely singers singh sinks sins sioux sip sis sits sixteen sixty sizing skate skating sketch skies skinny ' +
      'skirts skull slam slashdot slate slavery slaves slayer sleeps sleeves slice sliding slipknot slopes slovak ' +
      'slower slr smallest smartphone smash smiled smiles smilies smiling smithsonian smtp smugmug snack snacks snmp ' +
      'snowboard snowboarding soa socialist socially socio sock sockets soda softball soils solicitation solidarity ' +
      'solitaire som somalia sometime sonoma sooner sophomore sore sorting sorts souls sounding soundtracks sour ' +
      'sourcing southampton southeastern southwestern sovereign soy spacecraft spacious spank sparc spares spark ' +
      'sparks spas specialize specializes specializing specially specialties specifying specimen specimens spectra ' +
      'spectral spells sperm spermshack sphere spicy spies spike spill spinal spine spinning spiral spite splash ' +
      'spokane spokesman spoon spotted spreading spreads spreadsheet springer squares squash squid squirt ssh sta ' +
      'stafford stain staind stained stairs stake stakes stan stance standardized staples starbuck''s stark starr ' +
      'stating stationary stationery statistically statue stay''d stays steak steal stealth steele steep stefan stein ' +
      'stems stephanie stephens stepped stepping stern steroids stevenson sticky stiff stimulate stimulation stir ' +
      'stitch stockholm stocking stockton storesshop storing storms stove straightforward strains stranger strangers ' +
      'straps straw strawberry streak strengthening stressed stretched stretching strikes striking stripe stripes ' +
      'stripping strips strive strokes strong''s strongest struggling sts studs stuffed styling subaru subjected ' +
      'subjective subset subsidiaries subsidies substitution substrate subtle subtotal subunit suburban suburbs ' +
      'subway succeeded successes successor suede sufficiently suffolk sugababes suggesting suited summaries ' +
      'sundance sung sunlight sup superintendent superman superstore supervisors supervisory supplemental ' +
      'supplementary supplying supportive suppression supra surge surgeon surgeons suriname surprising surprisingly ' +
      'surrender surrounded surroundings surveyed survived surviving survivor survivors sushi suspected suspend ' +
      'suspense sustain sutton suv suzanne svn swallow swan swaziland sweat sweater sweatshirt sweep swift swimwear ' +
      'swinging switchboard switched swivel syllabus symbian symbolic symmetry sympathy symptom synchronization ' +
      'syracuse systemic tac tacoma tactical tactics tahoe tai tailored taipei tajikistan talented talents tamil ' +
      'tanning tara targeting tariff tarot tas tasmania tastes tasting tasty tattoos tawnee taxable taxonomy ' +
      'taxpayer taxpayers teaches tear tec technically technicians technorati techrepublic teddy teenagers tees ' +
      'telecharger telecommunication telefonsex telegraph telephones telescope televisions telnet tempo temporal ' +
      'temporarily tenants tendency tends tens tenth tents tenure ter teresa terminals terminate terminated ' +
      'terminology terra terrain terrier terrific territorial tesco tester testers testified textiles thames ' +
      'theatres theatrical theodore theological therapies therapist therapists thereafter therein theta thinkpad ' +
      'thirds thirteen thorough thr threatening threesomes threw thrice thriller throne throughput throwing thrown ' +
      'thrust ths thyroid tibet tibetan tick ticker ticketmaster tickling tightly til tiles tilt timeout timetable ' +
      'timor tina tions tis tissues titan titanic titled tittens tivo tmp toast toc toddler todo toes togo token ' +
      'toledo tomato tomatoes tomb tome tonga toolkit toons tooth topical topology tor torch torn torque torrent tot ' +
      'tote touched touching touring tourists towel towels toxicity trac traces tract tractor tracy traded trader ' +
      'traders traditionally trafficking tragedy tragic trainers traits transcripts transferring transformed ' +
      'transformers transforming transient transitional transitions translator translators transmit transmitter ' +
      'transparency transplant transplantation transvestite transvestites trapped traps trauma traveled traveller ' +
      'travellers travelling travels travis treasures treats tremendous trent trevor tribunal trilogy tripod triumph ' +
      'trivial trojan trolley trophy troubled trousers trout trucking trumpet trustee trustpass trusts tsunami ' +
      'tuberculosis tubing tucker tulsa tumors tuned tuner tungsten turbine turkmenistan turks turnover turtle ' +
      'tuscany tutor tuvalu twain twentieth twilight twp txt typed typepad uae ucla udp ufo ukrainian ultram ' +
      'ultrasound umbrella unauthorized unbiased unc uncategorized uncertain unchanged unclear uncut underneath ' +
      'understands undertake undertaking underwater underway undo unemployed unesco unfair unfortunate uni unicode ' +
      'uniforms uniquely unlawful unlock unnecessary unofficial unprecedented unreal unsecured unspecified unstable ' +
      'unsure unused unwanted unwrap upc upgraded upgrading upon''t upright upset upstream upward uranium urge urged ' +
      'uri urine urls us''d usability usable usda useless usenet usher usps uss utilize utilized utilizing vac ' +
      'vacancy vacant vaccines vagina vaginal vaio vale valencia valentines validate validity valves vampire vanessa ' +
      'vanilla vanity vans vanuatu vapor variability variance variant varies varieties varro''s varsity varying ' +
      'vascular vase vatican vault vcd vcr vectors vegetarian vegetation velvet vent ventilation ventura ventures ' +
      'venus vera verb verbal verdict verisign verlag versa versatile vertex vest vet vga viable vibrant vibration ' +
      'vicinity vicodin vids viet vietnamese viewers viewpoint viking vin vince vine vineyard violate violated ' +
      'violet violin viral virtue vis visions visualization visually vitro vivid vivo vodafone volatile volunteering ' +
      'vonage voor voter voucher vouchers voyage voyager voyuer vsnet vuitton vulnerabilities wade wagner wagon ' +
      'waist waited waiver wallet wallis walnut walsh walt walton wan wap warcraft wardrobe ware warehousing warfare ' +
      'warn warned warrants warriors warsaw warwick washed washer wasted wastes wastewater waterford waterfront ' +
      'waterloo waterproof watershed wavelength weakness weaknesses wealthy weaver webb webcast webcasts weber ' +
      'webmail webpage webring webs websphere wedge wee weed weezer weigh weighing weighted welcomed welcomes ' +
      'welding wendy wesley westminster weston wetlands whale whatsoever wheelchair wheeler whereby wherein ' +
      'whichever whip whirlpool whistler whites whitney whoever whois wholesalers wholly whore widespread widget ' +
      'widow wikimedia wiley williamson willie willingness willis willow wills wilmington winchester winnipeg winnt ' +
      'winxp wires wiring wish''d wished wishing wit withdraw withdrawn wither''d wives wizards wma wolves wondered ' +
      'wonders wong wont woo''d woodland woody worcester wore workflow workout workstation workstations worm worms ' +
      'wound wounded wounds woven wrapped wretch wrist writings wto wwe wwii xenical xerox xlibs xmas xsl xxxx yacht ' +
      'yale yang yankee yankees yarn yds yearly yeast yemen yen yields yugoslavia yukon zeppelin zhang zinc zodiac ' +
      'zoloft zombie zurich '),
    (Cost: 72; Words:
      'aba abandon abbott abdominal abn absorbed abuses accidentally acclaimed accomodation accountancy ack ' +
      'acknowledgement acknowledgements acronyms acta activex actresses acupuncture addict addr adhd adhere adj ' +
      'administering admiral admits adorable adsense advancing aero aesthetic afb afp aftermath agendas aggregation ' +
      'aggression agreeing ahmed airmail aix akon alba alexa alexandra alibaba allergic alliances allocate ' +
      'allocations allowable allowances alprazolam alr alta altar alteration alterations ama amatuer amature amazed ' +
      'ambition amc amending ames amethyst amex amherst amid ammunition amortization amplitude ams analogue analytic ' +
      'andersen angelo anglo angus annapolis annotate announcing annuity antarctic anthem anticipate anton anxious ' +
      'anyways apa apologize appellate appl applicability approvals approves aquaculture arabian archer archery ' +
      'archival arguing arial ariel arin arithmetic armani armenian armour arose artillery asc ashes ashton asians ' +
      'asphalt aspire assemble assertion asshole assortment astro astronomical atlantis attacking attain attainment ' +
      'attracting attributable attribution augmentation augustine authenticity authored autocad autographed autonomy ' +
      'avalanche avant averaged avian awhile axe baccarat backbone backpacking backpacks badges bait baltic baptism ' +
      'barker barrels bartlett basil bathing battalion batting baxter bbb bea beams becky beers beethoven beg behold ' +
      'bei bel believers bellevue bending benton berg bergen berger biased bilder billings binder bindings ' +
      'biographical bioinformatics biomass bipolar birch bis bishops bitches bites bittorrent blackburn blackpool ' +
      'blackwell blanc blaster blended blender blends blessings blossom blows bluegrass boasts boiler boiling bombay ' +
      'bonded bonding boo bookstores boone bordeaux boris borrowed bose bounded bournemouth bowel braves bravo ' +
      'breastfeeding breeders brendan brewer brewing brides bro broadcasts broadly brushed bsc bubbles buchanan ' +
      'buckle budgeting bulldogs bulletins bullets bur burger burgundy bury busch buster butterflies bylaws cabling ' +
      'caesar cafes caffeine cairns caldwell calf calorie campground canary cancers candid cannabis canned ' +
      'capacities capturing cardboard cardiology carisoprodol carpets carte cary cashier cassettes casualties ' +
      'catalogues catches cavity ccc cdrom celebrates celexa celine cellar cellphone centennial centralized cereal ' +
      'ceremonies certainty certify cervical champ champaign chanel changer chap chasing chateau chatham chats ' +
      'chattanooga checkboxes checksum cheek chennai chesapeake chestnut chiang chipset chocolates chord christie ' +
      'chung cigars cimel cinderella cinemas cinnamon cites clarence clarion classicvacations classmates claudia ' +
      'claus cle cleansing clergy clipboard clive clones closeout clover clown clues clustering clyde cme cnc coarse ' +
      'cobalt codec cody cohort coldplay collaborate collects colonies colt comet comma commenting commercially ' +
      'communion compensate competencies competency competitiveness complained complaining completeness completes ' +
      'compositions comprehension comprise conceived concerto cond condemned condoms condosaver confessions confirms ' +
      'conflicting conformance conformity congressman connie conquest conserved constituents constr constrained ' +
      'constructing consulted consume contiguous continents contingency contingent continuum contra converse ' +
      'convincing coop cooperate coping corel corey corinthians cornerstone corona corpse corr corrective correlated ' +
      'cortex corvette cosmos costing counselors countdown counterparts coursework courtney cpc cpus cracked ' +
      'cracking crawl creators credible crews crosses crossover crossroads crushed csa cues cuff cultured cumbria ' +
      'curiosity curved customizable cutlery cuz cypress damaging damned dane darby dartmouth dataset davenport dds ' +
      'deb debra debtor decals decatur decker declarations declining decoder decomposition deductions deficiencies ' +
      'deliberately demolition demons denis dent denton denying dep depicted depths derbyshire deskjet destroying ' +
      'detecting deviations diablo diagnose diagonal diaz diecast differs digestive digging dilemma dion dior ' +
      'directional directives directorate directs disadvantaged disadvantages discharged disciples dismissal ' +
      'disneyland dispersion displaced disposed disruption disturbance diva divers diversified dividing dixie dmc ' +
      'doesnt dogg dominate dominion dong donkey dora doubled doubts dough doughty downward drafts dreaming dresden ' +
      'drills drummer dryers duct dudley duluth duly dungeon dupont dwarf dynamically easton eaton eats ecc eclectic ' +
      'eddy edi edmund eighteen elders electromagnetic electrons eliminates ella elm elton emc emphasized empires ' +
      'employs empowerment emulation enclosures encoder encouragement endurance energetic enforced engl engraved ' +
      'enhances enlightenment enquire enrichment enron entertain enthusiastic entitlement env epidemic epilepsy ' +
      'equestrian equitable erase erection ernst ers esa escaped escrow espanol esq este eta ethanol ethereal ' +
      'etiology evangelical evenings evolve exchanged excludes excursions exe exemptions exercised exhausted ' +
      'exhibited exhibitor exile explanatory exported exporter exporting exposures extern ezine faa fab facesitting ' +
      'facilitating facsimile factories factual faint fao farewell faroe farrell farther fats faults faux fav ' +
      'fayetteville felony fema feminine femme feng ferdinand fertilizer fetal fetch fierce fills filtered ' +
      'filtration financed finepix fixture flap flavors flaws flea fleming flock flop folded folklore followers ' +
      'foregoing foremost formulated fortran fortress fortunate founders fountains fourteen fowler fracture fragile ' +
      'frameworks fran franchises franco frankie fraternity freebies freed fremont friction frontgate frontline ' +
      'fucks fujifilm fulfilled fulfilling fulfillment furnace furnish fuse futuna gainesville gala gallons galway ' +
      'gamer gao gardener garfield garments garner gavin gcse gdb gears geeks gemstone genetically genocide genomic ' +
      'gentoo geoffrey georges georgian gerard germans gerry ghosts gigabit giles giovanni glacier gland glassware ' +
      'glendale glimpse glitter glossy gloucestershire goggles goldberg gonzalez goodwill gown gpa grabbed graffiti ' +
      'grandparents grapes graphite grassroots gratuite grease grenadines griffith grilled grills grim grinding ' +
      'grips groom grouped growers guitarist gut gutenberg hai hail haired hale halfway hallmark halt handicapped ' +
      'harmless harp harriet harrisburg harvesting haul havana hawkins hawks hazel hcl headaches headphone heap ' +
      'heathrow heh heidi helicopters helix helpdesk hemisphere henri hep herd heroin hertfordshire hgh hickory hier ' +
      'hierarchical higgins highlighting hillary hipaa hips historian historians hitch hmmm hogan homestead honesty ' +
      'honorary hooded horde hormones hospice hoteles hotspot hotspots houghton housed housewife howell httpd ' +
      'hubbard hug hum humorous hunk hurts hutchinson hvac hype hyper hypermail hypnosis icc ics ida identifiable ' +
      'ideology idg iec ifdef ignorant illnesses illuminated imagined imap imperative implants importers importing ' +
      'impressum imprisonment improper inaccurate inbound incense incidental inclined incomes inconvenience ' +
      'incremental incumbent indicative induce indy inevitably inference inferior infiniti inflammation inflatable ' +
      'informations infospace inmates innocence insest insightful insist insisted inspected instability institut ' +
      'instructed insulated insurers integrates intercontinental intercourse interiors interpretations interpreters ' +
      'interpreting interrupted intra intrinsic inuyasha invaluable investigative inviting invoked ions ipsec irene ' +
      'irons irregular irwin isaiah islander issuer ita ithaca jabber jackpot jacks janeiro jars jaw jeanne jeeves ' +
      'jennings jeremiah jerk jew jewels joanne jockey jolie jolly joomla journeys judaism jude judgments jukebox ' +
      'jumps juniors kappa karate kashmir kat kathryn kauai kawasaki kayak kayaking kendall kerr keygen keystone ' +
      'kidding killers kilometres kindness kinetic kirby kisses kitchens kite kitten klaus knocked knot knots ' +
      'kontakt kos kris kuala kudoz lac lag lagoon lambert lame lantern lao lasers lasted lasts latency lattice ' +
      'laughs lawson lawsuits learns leased ledger legion legislators lei leica lend lengthy lesbo lesions lester ' +
      'lethal letras levi librarians licences licensors lien lilly lincolnshire lindsey lineup linkin lipid listserv ' +
      'liter lithuanian livingston loader lobbying lobster localhost locality locating locus loft logon lois ' +
      'longitudinal loser lotto lowered lsu lump lumpur luna lungs lush lust lymphoma lyons macs madthumbs mafia ' +
      'magnum mah mahogany mains mal malaysian malicious managerial mandarin mandated manifold manipulate manson ' +
      'manuscripts marcos mare marin maroon marrow marx massacre masterpiece mates matrices matte mayotte mcafee ' +
      'mccartney mclean melanie mellon melt melting menopause mentions ments mer mergers merrill messy metering ' +
      'methodologies mets mfr mgm michaels mick microscope microscopy mikes milestone milestones milford millionaire ' +
      'ming ministerial miranda misconduct misses missiles missionary misty misuse mixers moderated moderately ' +
      'modulation molded mommy monarch monogram mont monty monuments morrow mortal mosquito motif motivational moto ' +
      'mri msnbc multicultural multiply murdered muscular muse mushrooms musicals mustard nanny nanotechnology nasal ' +
      'nassau natal nate natl nautical ned neglected neighboring networked neurology neuroscience neutron nexus nfs ' +
      'ngc nib nichols nicht nicolas nielsen nigel nineteenth ninety nip nitro niue nominees norms norris ' +
      'northampton northeastern nowadays nsa nsu nws nylons nyt oath obey objections obliged offences offenses offs ' +
      'ogg oldies oldsmobile olsen olson onions openly oprah optimistic optimizing orbital ord ore organisational ' +
      'orient originals originated originating ornament osama osha oss osteoporosis otto outbreak overland overlay ' +
      'overlooking override owning oxidation oyster pablo paced padding pains pakistani palms pals panoramic pans ' +
      'pant pantera paperwork paradox parity parkinson parole parrot parsing parsons partitions pascal passages ' +
      'pastoral patron payload peek penguins peoria pep perez perimeter perpetual persistence personalised ' +
      'peterborough pharma phat phe philippe philosopher phonephone photon phs pictured pid pigeon pines piping ' +
      'pistol pitcher pitching pity placebo playoff pleasures plum podcasting poisoning policing politician polk ' +
      'pollutants polymers polynomial ponds popcorn pops populated porto positives possessed powerbook powerpc ppl ' +
      'practiced praying precedence precursor predictable predictive predominantly premise prentice presenter ' +
      'preteen prevailing prima prism prisons proactive probate probing problematic proceeded profiling prolonged ' +
      'prone prophecy proportions proposing props prose prospectus protectors prototypes psc psu psychologist ' +
      'publishes pueblo purity pursued pussies putnam qos quasi queer quickcheck quicker quincy quo quot rabbits rad ' +
      'radial radiator rafael railways rams ramsey randomized ranged ras rave rbi reactive readme realised realities ' +
      'realization realtime rebuilding rebuilt recalled recap recherche recombinant reconditioned recovering ' +
      'recruiter rectangle recycle redesign redevelopment redistribute referee referendum refreshing refrigeration ' +
      'refuses regimes regs regulating rejects relational relieve reluctant remediation rene renee renovated rented ' +
      'repairing repeating repec repetitive replacements replay reportedly reps req resale reserveamerica reside ' +
      'resides resignation resolving resting restoring restraint restrictive rests rewarding rewrite rewritten rey ' +
      'rhino rib ribbons rig rigorous riot ripped risen rite ritz rivals roach roadmap roasted rockets rocking roe ' +
      'rosemary rotate routinely rpc rsvp rubbish ruin ruler runoff runway rupee rushing rusty sabbath sack saloon ' +
      'salvage samson sanchez sandwiches sanitary santana sapiens sar sars satisfies saturated saunders sausage ' +
      'savers savvy sax sbin scalable scalar scaled scams scare scarlet scheduler schoolgirl schooling sco scooters ' +
      'scriptures sculptures seagate searchsearch seated secs secsg secunia seether seiko seismic seldom seminary ' +
      'sendmail sentencing sequencing serbian serenity sergeant sermon ses sesame settlers seventy sexe seymour sha ' +
      'shack shaking shave shaving shear shelley shelters sheridan shifted shinedown shire shocking shocks shook ' +
      'shoots shortest shortlist showroom sidebar signifies silva similarities sinclair sings singular sirius situ ' +
      'sizeof skeleton sketches skincare skyline slac slash slaughter sleek slices slips smarter smoked smokers ' +
      'smoothly snakes snoop snyder sobre sofia softcover soho solicitor solicitors solids solvent someday sonata ' +
      'sophie sorrow sos sounded sovereignty spacing spanning sparkling spear specificity spectroscopy speculation ' +
      'speedway speedy spi spices splitting sponsoring spontaneous sportswear spouses spruce squadron squeeze stacks ' +
      'stacy staffordshire stakeholder standby stanton staring starters statues steadily stealing steelers stella ' +
      'stellar stewardship sti sticking stills stimulating sting stochastic stoke stole stool stools strait ' +
      'stratford stresses striped stripped stroller struggles stu sturdy submarine subpart subscribed subsidy ' +
      'substantive substituted subsystem subtitle subtitles suburb subwoofer succession successive sudoku sued ' +
      'sulfate sulfur summarized summers sums sundays supermarket superstar supervised supp supper supporter ' +
      'supposedly surfers surnames susceptible suspects suspicious swamp swansea swarovski swear sweaters ' +
      'sweatshirts sweets swelling swept swinger switchfoot swords sylvia symmetric synergy syrian syrup taboo tack ' +
      'tailor tallahassee tang tangible tango tao tapestry taps tariffs tate tau tavern tcl teachings teaspoon ' +
      'teenager tele temptation tenders tentative terrestrial terri tertiary textures tha thb themed theo thief ' +
      'thornton thoughtful threaten thrill thrillers thunderbird tiava tiff timed timeless timeshare tnt toddlers ' +
      'toggle toilets tokelau tokens toni tonnes torah tornado torres tos toss touches tow towing townsend tracing ' +
      'traction trainee transexuals transformations transformer transported transporter trays treaties triggered ' +
      'trivium trong troop troubles trump tsp tty tuna turf turquoise turtles tutoring tyne tyr ubuntu uid umd uml ' +
      'unacceptable unanimous unanimously uncertainties uncomfortable uncommon undef undergo underworld undoubtedly ' +
      'unhappy unisex unite unpaid unpublished unrated unregistered unrelated unresolved upholstery uploading ' +
      'uploads upside upstairs urbana urges urinary userpic utf utterly vaccination vague valerie validated vanguard ' +
      'variants vauxhall vega vegan vein vending verbatim veronica verses viewsonic vinci vioxx visas vladimir vlan ' +
      'volatility volcano vous wallets warmer warmth warns warwickshire wasting wat webhosting webmd weeds weiss ' +
      'welch welcoming werner wes wetland whales whistle whitman wigs williamsburg wiltshire winamp winding winery ' +
      'winnie wipe withheld witnessed wks wmv woke wolfgang woo woodstock woodward wording workbook workload ' +
      'worksheet workspace worries worthwhile wrapper wraps xavier xemacs xii xslt xtreme yachts yay youngest yuan ' +
      'zebra zelda zerodegrees ziff zion zoofilia ')
  );

  RussianTiers: array[0..13] of TWordTier = (
    (Cost: 16; Words:
      'в '),
    (Cost: 20; Words:
      'и '),
    (Cost: 24; Words:
      'на '),
    (Cost: 28; Words:
      'года из по с '),
    (Cost: 32; Words:
      'а англ был году для до к как области от районе род также '),
    (Cost: 36; Words:
      'была во входит год деревня его за или не о он после при россии село советский состав сша что является '),
    (Cost: 40; Words:
      'август августа автобус ага административный адрес адреса алло американский апрель апреля без берем берет ' +
      'берешь беру берут благодарю близко блин более болен болит больница большая больше большие большое большой ' +
      'брал брала брали брат брать будем будет будете будешь будто буду будут будь будьте бы бывает бывало были было ' +
      'быстро быть в-третьих важно важный вам вами вариант вас ваш ваша ваше ваши вашу вверх вдруг ведь везде весной ' +
      'весь вечер вечером взял взяла взяли взять видел видела видели видеть видим видимо видит видите видишь видят ' +
      'вижу вместе вместо вниз во-вторых во-первых вода возможно возраст возьми войны вон вообще вообще-то вопрос ' +
      'вопросу вопросы восемь воскресенье вот вперед врач временем времени время все всегда всего всем всех встреча ' +
      'встречи встречу всюду вся вторая вторник второй вчера вчерашний вы где где-то главный говорил говорила ' +
      'говорили говорим говорит говорите говорить говоришь говорю говорят годах годы город города городе городом ' +
      'готов готова готово готовы да давал давала давать давно даем дает даешь даже дай дайте дал дала далеко дали ' +
      'дать даю дают два две дверь девочка девушка девять декабрь декабря дела делаем делает делаете делаешь делал ' +
      'делала делали делать делаю делают дело делом делу денег день деньги десять детей дети деятель дней днем дни ' +
      'дня доброе доброй добрый договор договора документ документы должен должна должно должны дом дома домой домом ' +
      'дому дорога дорогая дорогие дорогой доставка доставки дочь друг друга другая другие другое другой другом ' +
      'другу друзей друзья друзьям думаем думает думаете думаешь думал думала думали думать думаю думают еда едем ' +
      'едет едете едешь еду едут ее ей ему если есть ехал ехала ехали ехать еще ею ждал ждала ждали ждать ждем ждет ' +
      'ждешь жду ждут же женщина живем живет живете живешь живу живут жизни жизнь жизнью жил жила жили жить забудь ' +
      'забыл забыла забыли забыть завтра завтрашний заказ заказа заказы заканчивает заканчивать заканчиваю закончил ' +
      'закончила закончить закрой закрывать закрыл закрыла закрыть замечательно занят занята заняты зато зачем ' +
      'заявление звонил звонила звоним звонит звонить звонишь звонка звонок звоню звонят здесь здорово здоровье ' +
      'здоровья здравствуй здравствуйте зимой знаем знает знаете знаешь знал знала знали знать значит знаю знают ' +
      'идем идет идете идешь идея идти иду идут извини извините им имени именно ими имя иногда иной институт ' +
      'интересно интересный интернет искать итак их ищет ищешь ищу июль июля июнь июня каждая каждое каждый кажется ' +
      'как-то какая какие какое какой какой-нибудь какой-то каша квартира кем клавиатура класс когда когда-то кого ' +
      'код комната компьютер кому конечно короче которая которое которые который кофе красивая красивое красивый ' +
      'кровать кроме круто кстати кто кто-нибудь кто-то куда куда-то купил купила купим купит купите купить купишь ' +
      'куплю купят кухня ладно лат легко лежал лежала лежат лежать лежим лежит лежишь лежу лет летом ли либо лишь ' +
      'логин лучшая лучше лучший любил любила любили любим любит любите любить любишь люблю любят людей люди людьми ' +
      'людям магазин май маленькая маленький маленькое мальчик мама март марта мать машина машину машины мая ' +
      'медленно между меньше меня месяц месяца метро минута минуты мир мира миром миру мне мной мною мог могла могли ' +
      'могло могу могут мое можем может можете можешь можно мои мой молоко мою моя мужчина мы мышь мясо наверное над ' +
      'надо назад название найди найду найти нам нами написал написала написан написано напишем напишет напишете ' +
      'напишешь напиши напишите напишу напишут нас население находится начал начала начали начать начинаем начинает ' +
      'начинаешь начинать начинаю начинают наш наша наше нашел наши нашла нашли нашу недавно недели неделя нельзя ' +
      'нем нему неправильно нет нечего нею ни нибудь нигде никогда никого никто ними ниче ничего ничему но новая ' +
      'новое новые новый номер номера норм нормально ноутбук ночи ночью ноябрь ноября нравилась нравилось нравится ' +
      'нравятся ну нужен нужна нужная нужно нужны нужный об образом огромное один одна однако одни одно окей окно ' +
      'около октябрь октября она они оно оплата оплаты опять осенью ответ ответил ответила ответим ответит ответите ' +
      'ответить ответишь ответы ответят отвечает отвечаешь отвечал отвечаю отвечу отдельно отец открой открывать ' +
      'открыл открыла открыть откуда отлично отправил отправила отправить отправлено отправлю отправь отсюда оттуда ' +
      'отчет отчета очень ошибка ошибки ошибку папа папка парень пароль первая первое первый перед писал писала ' +
      'писали писать письмо пишем пишет пишете пишешь пишу пишут плохая плохие плохое плохой площадь под подожди ' +
      'подождите подруга подруги подскажите подумаем подумает подумаете подумаешь подумал подумала подумаю подумают ' +
      'поезд пожалуйста позавчера позвони позвонил позвоним позвонит позвоните позвонишь позвоню позвонят поздно ' +
      'пойдем пойдет пойдешь пойду пойдут пойти пока пока-пока покупка получено получил получила получить помнил ' +
      'помнила помним помнит помнить помнишь помню помнят помог помогите помогла помогу помогут поможем поможет ' +
      'поможете поможешь помочь понедельник понимаем понимает понимаете понимаешь понимал понимала понимать понимаю ' +
      'понимают понял поняла поняли понятно поселения последний последняя послезавтра посмотрел посмотри посмотрим ' +
      'посмотрит посмотрите посмотришь посмотрю посмотрят потом потому похоже почему почему-то почта почти пошел ' +
      'пошла пошли поэтому правда правильно прекрасно привет приветик приветствую придем придет придешь приду придут ' +
      'приедем приедет приедете приедешь приеду приедут приехал приехала прийти приложение пример примеры причина ' +
      'пришел пришла пришлет пришлешь пришли пришлите пришлю про проблема проблему проблемы проверил проверила ' +
      'проверим проверит проверите проверить проверишь проверь проверьте проверю проверят программа программы продал ' +
      'продать прости простите просто простой прочитай прочитал прочитала прямо пятница пять работа работаем ' +
      'работает работаете работаешь работал работала работали работать работаю работают работе работой работу работы ' +
      'равно рад рада рады разумеется район района рано ребенок редко результат река реки республики родители ' +
      'российский российской рублей рубль рыба рядом сайт сам сама самая сами само самое самолет самый сахар ' +
      'свободен свободна свободны свое свои свой свою своя сделаем сделает сделаете сделаешь сделал сделала сделали ' +
      'сделан сделана сделано сделаны сделать сделаю сделают себе себя сегодня сегодняшний сейчас секунда сельского ' +
      'семь семья сентябрь сентября сестра сеть сидел сидела сидеть сидим сидит сидишь сидят сижу скажем скажет ' +
      'скажете скажешь скажи скажите скажу скажут сказал сказала сказали сказано сказать склад сколькими сколько ' +
      'скоро слева следующая следующий словно сложный слушаем слушает слушаешь слушал слушала слушать слушаю слушают ' +
      'смотрел смотрела смотрели смотреть смотрим смотрит смотрите смотришь смотрю смотрят смысл снова собой собою ' +
      'совещание совсем согласен согласна согласны соль сообщение составе составляет спасибо спокойной способ справа ' +
      'справка спрашивает спрашиваешь спрашивал спрашиваю спроси спросил спросила спросить сразу среда среди ссср ' +
      'ссылка старая старик старое старуха старые старый сто стоим стоимость стоит стоишь стол стою стоял стояла ' +
      'стоят стоять страна стране страница страны студент стул суббота суп супер счастья счет счета сын сюда та так ' +
      'такая такие таким такое такой такси там твое твои твой твою твоя те тебе тебя телефон телефона телефонный ' +
      'территории типа то тобой товар товары тогда тоже только тот третий три трудно туда тут ты тысяча у уважаемая ' +
      'уважаемый увидимся угу удачи уже узнаем узнает узнаете узнаешь узнал узнала узнаю узнают укр украины улица ' +
      'улице улицы университет урок утро утром учитель учу файл файлы фамилия февраль февраля фильм футболист хлеб ' +
      'хорошая хорошее хорошие хороший хорошо хотел хотела хотели хотелось хотеть хотим хотите хотя хотят хочет ' +
      'хочешь хочу хуже цена центр цены чай час часа части часто часы чего чей человек чем чему через четверг четыре ' +
      'читаем читает читаете читаешь читал читала читали читать читаю читают что-нибудь что-то чтобы чье чьи чья шел ' +
      'шесть школа шла шли экзамен экран эта эти это этот я январь января ясненько ясно ' +
      'баг буфер ветку вроде глянь давай давайте деплой договорились задачу имхо классно коммит кста логи лол мерж ' +
      'минутку настроек обеда пасиб перезагрузи перезагрузить перезагрузка перезвони планерка попробуй попробуйте ' +
      'пулл пуш раскладка раскладку реально сборка сборку секунду секундочку скину скинул скинь созвон созвонимся ' +
      'спасиб срочно ссылку странно таки тест тесты успел успею фикс щас '),
    (Cost: 44; Words:
      'александр альбом армии берегу века вид впервые герой годов государственный греч группы двух длина доктор ' +
      'других европы занимает заслуженный затем игр из-за известен имеет исп истории итал клуб клуба коммуна коммуны ' +
      'которого которой которых место мировой москва наиболее населения настоящее наук немецкий несколько них ' +
      'область округ округа округе олимпийских партии первой переписи писатель политик поселение поселок премии ' +
      'призер провинции протекает против профессор рамках ранее расположен расположена рода российская русский ' +
      'сборной сельсовета семейства со совета союза спорта стал стала того том труда участие участник федерации ' +
      'франции французский центра церкви часть человека чемпион чемпионата член этого этой этом '),
    (Cost: 48; Words:
      'автор административно-территориального академии актер актриса александрович альбома американская ' +
      'американского американской араб бассейна бел британский веке великобритании великой версии виде видов ' +
      'включает включая владимир военный впадает впоследствии выступал вышел германии главным городского городской ' +
      'государства государственной граф группа губернии губерния данным движения департамент депутат деревни дороги ' +
      'другими единица епископ женщин журналист защитник здание земле значения иванович игра играх игры известные ' +
      'известный имеют империи империя индекс института искусства испании используется историк италии итальянский ' +
      'категории качестве кино кит класса книги коатуу команды компанией компании компания композитор конце котором ' +
      'края кубка культуры лауреат летних лиги линии мастер международного менее метров мире михайлович млн многих ' +
      'момент моря москве московской музей муниципалитет муниципального муниципальное названием нападающий например ' +
      'населенных науки национального национальной начале начало него нескольких николай носители ныне образование ' +
      'образования общества общине обычно одним одного одной озера озеро организации ордена основе основном остров ' +
      'острова отечественной относится париж педагог первого первым первых период песня плотность победитель позже ' +
      'позиции пол политический полузащитник помощью порт почтовый поэт православной представляет преимущественно ' +
      'премьера примерно приток производства происхождения прошел пункт пунктов раз различных расположенный ' +
      'расстояние растений регионе режиссера результате реке родился роли роль роман россия рсфср русской самым ' +
      'самых сборная сборную своего своей связи северной сезон села сельское сельсовет серии сил система системы ' +
      'смерти совет советского современной согласно соревнования составляло состоит состоялась состоянию ' +
      'социалистического специалист список сср стали станции станция старший стран студийный считается таких театра ' +
      'тем течение титул тренер трех турнир уезд украинский университета управления устье ученый фильма фильмов фон ' +
      'футболу футбольный художник центральной центром церковь частью чел чемпионат чемпионка честь числе число ' +
      'школы штат штата штате южной являются язык языке японии '),
    (Cost: 52; Words:
      'августе австралии австралийский автодороге автономного административная административно-территориальная ' +
      'административного административному азерб азербайджана азии академик алекса александра алексей америки англии ' +
      'английский андре андрей апреле арм армении армия архиепископ архитектор ассоциации асср атлетике безопасности ' +
      'беларуси беларусь белорусский благодаря ближайшие болг болгарии большинство большого бразилии бразильский ' +
      'британская британской бронзовый бывший васи василий васильевич веков вел великого вида виды вка владимирович ' +
      'власти власть влияние вновь водосборного воды воеводство военачальник военного войне войск войска вокруг ' +
      'вологодской волости волость вооруженных восток востоке восточной вошла времен вскоре встречается второго ' +
      'втором входил входила входило входят выборах выборы выпущен выпущенный высота высоте выступает генерал ' +
      'генерал-майор генри глава главного главной главных городов городском государственного гражданской границе ' +
      'греции груз данный данных дважды двукратный двумя действие действия действующий дел деления деятельности ' +
      'деятельность джеймс джон джона дивизии дивизия династии дипломат директор диск дистанции дмитрий должность ' +
      'драматург европе единственный жанре железнодорожная железной женской женскую живописец животных жителей ' +
      'журнал журнала зависимости занимал занял западе западной записи звезда звезды земли зимних значение золотой ' +
      'зрения ива иван игрок известна известная известно известного известных изменения изначально имел именем ' +
      'императора индии информации искусств испанский использовать исследований исследования исторических историю ' +
      'история италия кавалер каз казахстана калифорния канадский канады кандидат кантон кантона карьеру карьеры ' +
      'километрах китая книга кнр князя количество команд команда командир комитета компаний комплекс контракт конца ' +
      'корабль королевство король короля которому которую которым крае край красной крепость крупнейших крупных ' +
      'кубок левому левый легкой ленинград ленинградской линия литературы лондон лучших мае мария медали ' +
      'международной международных места месте местного министерства министр мифологии миха михаил многие много ' +
      'множество модель монастырь море москвы московского мост мужчин музыкальный музыки муниципалитета ' +
      'муниципальном наград назван названия называется называют народ народного народной народный народов наряду ' +
      'населенные населенный научных находился находятся национальный начиная ней некоторые некоторых немецкая ' +
      'немецкого несмотря нид ниже нижегородской никола николаевич ним новгородской нович нового новой нью-йорк ' +
      'обеспечения обладатель обороны общего общей общественный общество община общины объект объектов одновременно ' +
      'одноименного одноименной одном означает означать октябре олимпийский организаций организация орден оскар ' +
      'основан основана основателей основатель основной основные основу особенно острове островов открыт отличие ' +
      'отца официально официальный очередь палаты памятник париже парк партия певица певицы первом первоначально ' +
      'первую первые переводчик периода персонаж персонажей песен песни петр петрович пиньинь писателей писателя ' +
      'питер площади победу подсемейства подчиняется позволяет позднее поле полка полностью польская польский польше ' +
      'польши помимо помощи пор поселка поскольку пост построен почетный права правительства правительство правому ' +
      'председатель представителей представители представитель представлен президент президента премию ' +
      'приблизительно принадлежит приняли проведения провел провинцию провинция продюсер проект проекта прозаик ' +
      'произведений произведения происходит протяжении профессиональный проходит прошли псковской публицист пункты ' +
      'пути пяти работ работник развитие развития различные разных разработки разряде районного районов ран ' +
      'располагается расположенная расположено распространено расстоянии революции регион региона редактор редакции ' +
      'режиссер режиссером республика республике розыгрыш романа российского руководитель руководством рус русская ' +
      'русского ряд ряда самой самоуправления санкт-петербург своим своими своих святого святой север севере ' +
      'северная северо-востоку северу сезона секретарь селе сельский сельской серб серге сергей серебряный середине ' +
      'серия силы сингл систем системе систему скорость славы слова службы случае смоленской снятый собор ' +
      'собственное советник советская советской совместно современного содержит соединение созвездии создан создана ' +
      'создания созданный созыва солнца сообщества соответственно соответствии соревнованиях состоялся списке спустя ' +
      'стадион стало статус степени стиле стиля сторону стороны странах существует сценарист сыграл тверской театр ' +
      'тела телевидения теории термин территория тех техники технических течет тип топоним точки транспорта тур ' +
      'турнира турнире турниров тыс тысяч уезда украина умер университете упоминается упр управление уровне уровнем ' +
      'урожденная условиях устройства устья участвовал участников участница училище федорович философии фильмах ' +
      'фильме фин флота форма формирования формы франция фронта ходе хозяйственный хоккеист хоккею храм ' +
      'художественный хутор цвета целом целью центре частности чаще чемпионате чемпионатов чемпионом четвертый ' +
      'четырех численность член-корреспондент членов членом швед шведский швейцарии швейцарский швеции ширина широко ' +
      'шотландии шоу экономики эпохи эскобар этим этих этому эту юге югу юрий юрист являлась являлся языка японская ' +
      'японский ярославской '),
    (Cost: 56; Words:
      'авиакомпании авиакомпания авиации авиационная австралия австрии австрийский автодороги автомобиль автономной ' +
      'автора авторов автором административно административным администрации адыг азербайджанский акрон активно ' +
      'алексе алексеевич али алтайского альбомов альпы американским американских американском америке анатолий ' +
      'английского английской англия андреев андреевич анны антонио аргентинский аргентины арденны арене армения ' +
      'армией армянская армянский армянской артист артистка архангельской архитектора архитектуры ассоциация ' +
      'астероид аул африки бавария базе байон бангладеш банка барон бассейн баш башкортостан башкортостана башня ' +
      'беге бегу белого белоруссии бельгии бельгийский бельгия берег берега бертуччи библиотека битва битве близ ' +
      'блок бога богдановская боевых боец болгарский большим большинства больших большую борец борьбе борьбы ботаник ' +
      'братом братьев браунинг бригады британского брянской будучи букв бывшая бывшего бюллетень бюро валерий ван ' +
      'вариантов вариация вблизи ввс вдоль ведущий ведущих век великий великобритания величина велогонщик вена венг ' +
      'венгрии вернулся вероятно версия верхней верхний верхняя верховного весе весовой взрослых видео видимая ' +
      'виктор вильгельм вич вклад включается включают включен включена влади владимира владимирской властями ' +
      'влиянием вмс вне внимание внук внутренних внутри воду военной военных возглавил возглавлял возможность ' +
      'возничего возрасте войн война войну войсками вопросам вопросов воронежской ворота восстания восстановления ' +
      'востока востоку восточная восточнее восьми вошел вошли вплоть вратарь времена вручения всей вселенной всеми ' +
      'всемирного всему вский вследствие встречаются всю второе вторым входили выбор выборов выиграл выиграли ' +
      'вынужден выполнения выпуск выпущена высотой выставки выступавший выступала выступающий выступил высшего ' +
      'высшее высшей выход выхода выше вышедший вышла вышло газа газета газеты галактика галерея гарри гвардии ' +
      'генерал-лейтенант генерала генеральный генрих генриха георгий герб германия героев героя главе главную ' +
      'главные глубина глубине годом головы голосов голосования гомельской гонке гор гора горных городах городок ' +
      'городских государств государственное государственных государство граждан гран-при границы граничит графа ' +
      'графстве грейвз грейвза греческий греческого греческой григо григорьевич гродненской гроссмейстер грузии ' +
      'грузинская грузинский групп группе группу губернатор давления далее дальнейшем дании данной данные дат ' +
      'датский движение двое дворец дворянский дебютный девушек действий действительный действует декабре делам ' +
      'делению дель департамента департаменте депутатов деревне десятилетия детали детских джеффри джо джордж ' +
      'джорджа дидану директором дирижер дисциплине длиной дми дмитриевич довольно доктора документальный должности ' +
      'долина долине долларов доме домов дороге достаточно достиг достигать достижения доход дочери древнего другим ' +
      'другого думы евгений еврейской европейских европейского европейской единственным ежегодно епархии епископа ' +
      'жанра железнодорожной железных жена женская женского женщины жены жилых журнале журналистов заведение завод ' +
      'завода завоевал задачи заказник заказу закон законом закончился заместитель замок замужестве занимался ' +
      'занимают запад запада западная западу заслуги зачете защитника защиты звезд звездная здании зданий здания ' +
      'земля знак значительно значительную золотая зоне зоны зрителей ивана ивановской ивр игорь игравший играл игре ' +
      'идеи избран известной известность известны известным издание издания изданная измерения изображение ' +
      'изображения израильский израиля иллинойс имеется имела имен иметь индийский индия инженер инициативе ' +
      'иностранных интерес ирана ирландии исключением искусство испания испанского исполнил исполнитель ' +
      'исполнительный использовался использование использованием использования использует используют используются ' +
      'исследователь исток историческая исторический исторического исторической источниках итальянская итальянского ' +
      'итогам итоге июле июне йлович кавказский каждого каждой каждом казахская казахстан казахстанский калужской ' +
      'камаз кампании канада канаде канал капитан карелия карл карла картина картины кат каталога катастрофа ' +
      'категориях като католический католической качества киевской кинорежиссер киностудии кинофестивале кинофильм ' +
      'кировской кислоты китае китай китайская китайский китайского китайской кладбище классе книг книге книгу ' +
      'княжества князь количества колхоза команде командном командованием командой команду комарки комедийный комета ' +
      'коми комиксов комиссии комитет коммунистической комплекса композиция компьютерная конгресса конкурса ' +
      'константин конструктор контроль конференции конфликт кор корея королевского королевской королевства королевы ' +
      'королем короткие корпус корпуса костромской кпк красного красноярского красный кристаллы критик критики ' +
      'критиков крупнейший крупнейшим крупный крыла крым крыма крымской крымскотат кубке культура культурного ' +
      'курганской курской кыргызстана кэмпбелл латвии латыш лев левом легкоатлет легкоатлетка лейбле лейблом ' +
      'лейтенант леса лига лиге лидер лидером лий лит литвы литературе литературный литературовед литовского лиц ' +
      'лица лицо лодка лондоне лос-анджелес лос-анджелесе луи луны лучшие лучшую льва львовской льда льское лютор ' +
      'мадрид майкл макробертс максим малая малый мари марии марий марк марка марте массовой математик матери ' +
      'материала материалов матч матча матчах матче матчей матчи мвд медаль медалью медицинских международная ' +
      'международный международным мезорегиона мексике мексики мелких мере мест местах местности местные местных ' +
      'местом месяцев метод метра микрорегион милан миллионов министра министров миннесота мирового михаи мкртумян ' +
      'младший млрд многозначный многочисленные множества могилевской модели молодежи молодой момента монастыря ' +
      'морских морской московская мотивам мужской мужчины музее музея музыкальной музыкальных музыкант муниципальный ' +
      'муравьев мячом наблюдения награды награжден названа названий назначен называемый называли наибольшая наличие ' +
      'написанная направление направлении направления напротив народа народная насекомых наследия научной научный ' +
      'находилась национальная национальном национальную началась началом началось начался началу начальник ' +
      'начинается нашей нба ндр ндрович небольшой недалеко нее независимости независимость неизвестно некоторое ' +
      'немецкой необходимо неорганическое непосредственно несколькими нидерландов нидерландский нижнем нижняя ники ' +
      'николая нко нобелевский нов новых номером номинации норв норвегии ноябре нью-джерси нью-йорке оба ' +
      'обеих областей областного областях обозначения обработки образ образован образована образует обсерватории ' +
      'обучения общая общее обществе общин общину объединение объединения объем объема огайо огф одержал одиночном ' +
      'одноименном одноименный одну одобрен озер оказался океана окончания окончил окрестностях округов округу окс ' +
      'олег олимпиады олимпийского опера операции операция описан описания оппозиции определяется опубликованный ' +
      'орган организатор органов орденов орденом оренбургской оригинальной оркестр орловской орсини оружия основании ' +
      'основания основанная основанный основано основная основным основными основных остается остальные островах ' +
      'осуществляется отдельных отзывы открыта открыто открытый отличается относительно относятся отношений ' +
      'отношения отряда отсутствует отто оттон отцом офицер официальным охраны павел павлович памяти память папы ' +
      'парижа парка парламента парном партий партийный певец первенств первенства первенстве переводе переулок ' +
      'перечисленных перешел пермского пермском перс персонажа перу песню петра петров пианист писательница плато ' +
      'платформы племени площадью победителем победительница побережье побережья поверхности повести поддержка ' +
      'поддержку подобных подполковник подразделяется подряд позициях покровителем пола политики политическая ' +
      'политических политической полиции полк полковник полное полный половине половины положение положения ' +
      'полузащитника полуострова получения получили польского польской польша популярных породы портрет португалии ' +
      'порядка поселе поселении поселковой последнего последнее последней последние посол посполитой постоянного ' +
      'построена почитается поэзии поэтесса появился пояса прав правило правительстве правительством правления право ' +
      'правом православный правый праздник празднование практически пределами пределах предположительно ' +
      'предприниматель предприятие председателем председателя представлена представления представлены представлял ' +
      'представляют прежде президентом премий премия премьер-министр преподаватель пресвятой привело признан ' +
      'применение применяется принадлежат принимает принимал принцесса принял принято природы причем проблем ' +
      'провинций проводились проводился проводит проводится проводятся программ программирования программного ' +
      'продолжение продолжением продуктов проектов проекту проживало произведение производство производству ' +
      'произошло происхождение прокат промышленности пространства простых профессионального профессиональном ' +
      'проходил проходили процесс процесса процессе процессов процессора прошла прошлом прямой псевдоним псевдонимом ' +
      'психологии птиц путем путь пэн пятый рабоче-крестьянской рабочих радио раза развитию различными размера ' +
      'разные разработанная разработанный райо районах району ранга ранних раньше расположенное расположенной ' +
      'расположены распространен распространение рассказов растение растения раунде реал регионального региональных ' +
      'результатом результаты рейс рейтинге рек рекорд ректор реку ресурсов реформы речи решение решения рий рим ' +
      'риме римский римской ркка роберт роберта ров родилась родов рождении рождения рок-группы ролям российских ' +
      'роста руководил рум румынии руси русские русских русском рыб рыбы ряде рязанской сад самого санкт-петербурга ' +
      'санкт-петербурге саратовской сборник сборные свердловской сверху свет световых своем свыше связана связанных ' +
      'связано святых священник священной севера севернее северного северный северо-востоке северо-восточной ' +
      'северо-западе северо-западной северо-западу сезоне сезонов сельди сельском сельскому сельсовете семейство ' +
      'семи семье семьи сенатор сентябре сербии сербской сергеевич середины сериал сериала серий серию сети силами ' +
      'сильно сингла синглом скончался скрипач следует следующие слов словаря словац слово сложности служил случаях ' +
      'смог смоленск смысле сначала снят собора соборе собрание собрания событий события советских современном ' +
      'современные современный современных содержание соединенных создал создание созданная солдат соли ' +
      'соответствует сопротивления соревнование соревнований состава составила составляла составляют составная ' +
      'составной сотрудник софия социальных союз специализируется специализирующийся специально спортивный спорту ' +
      'спутник сравнению сражение среде средневековой среднего средней среднем средняя средств средства среды срок ' +
      'ста став стадионе сталинской стандарт старому статусом стать статьи статья стек стекла степанович степень ' +
      'стиль столица столице столицы стороне стрелкового стрелковой строительства строительство студентов студии ' +
      'суда судно судья существовавшая существования существуют сценарий счетом счету считался сыграла сына сыном ' +
      'сэда тат татарстан тауншип театральный текст текстов телеканале телесериал телесериала тельца теперь ' +
      'территорию тесно техас технологии технологий течении течения титулом той токио томас тому тони точка ' +
      'травянистых трад традиции традиционно традиционного тремя третьего третьей третья трехкратный труд ту ' +
      'тульской тура турецкий турнирах турции тысячи тюменской тяжелой тяжести удалось уефа ужасов узел уильям ' +
      'уильяма украине украинская украинского украинской управлением управлению упразднен упразднения упраздненная ' +
      'упраздненного упраздненный уровень уровня условия успех успешно усср установлен устар участвовали участием ' +
      'участии участия участники учебное фактически фамилии фамилий феврале федерального федеральной федор фестиваль ' +
      'фестиваля физик физики физической философ фильму фильмы финал финале финляндии флаг флорида форме форму ' +
      'формулой формулы французская французского французской фридрих фронт функции футбольного футбольной характер ' +
      'характера хикава-мару хмельницкой хозяйства хорв хорватии хорватский хосе хребта христа хуан художественная ' +
      'художника художников царства царя цветы центрального центральный центров церемонии церемония цзу чарте часов ' +
      'частей частиц частично человеческого чемпиона чемпионатах чемпионов черниговской чехии чехословакии ' +
      'чехословацкий чеш чешский чикаго чили чисел числа члены шайбой шахматист швеция шести школе шоссе шотландский ' +
      'штаб-квартира штатов экземпляров экономико-статистический экономист экономических экономической экранизация ' +
      'элементы эпоху эры эст эстафете эстонии этажа юар юга юго-востоке юго-востоку юго-восточной юго-западе ' +
      'юго-западной юго-западу югославии южная южнее южного южном южный юношеских языках языки языков языком ' +
      'яковлевич якутии яна январе япония японских японской '),
    (Cost: 60; Words:
      'абайской аббаси аббревиатура абердин-ангусскую абов абу авеню авиационный авраамия австралийской австрия ' +
      'австро-венгрия автоматизации автомобилем авторами авторы агентство агрогородок адвокат ' +
      'административно-территориальное административно-территориальному административной администрацию адмирал ' +
      'адольф адольфа адонис адресу аженуа азербайджане азербайджанской азиатских аймака айылного академией ' +
      'академической академия аквитания аккад аккерман аккуш акмолинской аксай актера актеров активности активный ' +
      'актов аламо алб алгоритм александров алексея алеппо алма-ата алтай алфавита альбоме альбомом альфа альянса ' +
      'американское анализа анатольевич английская английском андлау андреевна андреем андрея анимации аниме анна ' +
      'аномалий анри ансамбля анто антон антропологии апостольский аппарат арабского арбитр ардханаришвара аренды ' +
      'арестован аристократ армию арт артиллерийских артур архиерей архипелаге ассамблеи астана астрономии ' +
      'астрономом асука атака атаки атланте атомов аудитории аутентификации африке аэропорт аэропорта аэрофлот ' +
      'бабаджи баку балет банк барона барселона барселоне баскетболист бассейне батальона бахрейна бежал бейсбола ' +
      'белая белгородской белорусская белорусского белорусской белый белых бен-ами берегах берегов береговой беркли ' +
      'берлин берлине берри берримор бесхвостых библиотеке библиотеки биг-бенд бизнеса билл бильбао бинарное ' +
      'биологии биологических биржа биржи битвы бластоцисты ближе близости блоков блюда блюдо богини богородицы ' +
      'боевик боевые божества боксер боксер-профессионал болгария болгарской болезни болезнь боливийский большевиков ' +
      'большей большинстве большом бори борис борислав борисович борту борьбу боснии бою боя браз брата братья ' +
      'бренда брестской бригадир британских британском бронзовые бсср буква буквально бур бутана бухта буэнос-айрес ' +
      'бхуты бывшей быстрее бюджет бюджета вадим важнейших важных вале валенсии валентин валерьевич валовой варианты ' +
      'варшава вашингтон введен ввиду вдвое ведении ведет великим великое великомихайловский величайших величества ' +
      'величине величины венгерский венгрия вене венеция вернуться версию верст верхнего верхние верховьях вершины ' +
      'веселая весов весовых весьма ветви взаимодействие взглядов видам видами видах видеоигра видом виду виктора ' +
      'викторович вин вингер вино виргиния виртуальной витебской вице-президент включающая включены владение ' +
      'владения владимировна властью влиятельных внесен внешней внешних внутренней вод воде водой водорода воевода ' +
      'воеводства военное военнослужащий военнослужащих военным возглавляет возглавляли воздушная возле возможности ' +
      'возможностью возник возникли возрождения воинское волгоград волгоградской волейболу волны волокон вольного ' +
      'вольтера воронеж ворот воспитанник воспоминаний восстание восстановлен восстановление восточного восточном ' +
      'восточный восточных восьмой вошло впадения вполне временного временный вселенная всемирной всеобщих ' +
      'всероссийского всесоюзной вская вступил вський вторжения вторую вход входящий выбран выдающиеся выделяют ' +
      'выиграв выиграла выполняет выпуска выпущенная выпущено выражение высокая высокого высокое высокой высоту ' +
      'выступавшая выступать выступила выступили выступить выступлений выступления высшая высший высших вытекает ' +
      'выходил выходит вышли вэньчан габала газете галактик галактики галерее галереи гало гамбург гвардейского ' +
      'гвардейской гвардия гвинеи гдр генерал-полковник генерального генеральным геннадий гео геолог георгиевич ' +
      'георгиевский георгия германская герои герстнер герцеговины герцог герцога герцогство гибели гирке главными ' +
      'главы глаза глазго глобус глюкозо глюкозы гмина годами голландский головой гомельская гонка гонках гораздо ' +
      'горах горе горная горного горной горный городище городке городская городу горы государственная ' +
      'государственном гравер гражданин гражданская гражданских гражданского границ граница границу грант график ' +
      'графом графства графство гребец гребле греков греция греческих гриб григорий григорьев группой грэмми гуго ' +
      'густав дагестана дагестанская далмации дальнего данного данное данном дано дантас дата датская двадцати ' +
      'двадцать двенадцати двигателей двигателем двигатель двойная двойной двора дворе дворца дворянин дворянского ' +
      'двукратная двукрылых дебют дебютировал дебютного дева девичестве девы девяти девятый действительно действиях ' +
      'действующая деккерс делегация делится демократической денежных дерево деревьев десяти десятилетий деталь ' +
      'детройт детский детства детство деятелей джамоата джаната дже джейкоб джеймса джерри джесси джим джованни ' +
      'джозеф джоном джонс джоши джузеппе диалект диалло диаметр дивизион дивизионе дизайн дизайна дизайнер дин ' +
      'динамо династия дипломатические директора директоров диска длинные длину дмитрия днепровский документальных ' +
      'документах документов домашних дометий дон дональд донецкой дону дончев дополнительные дорог дорогу дословно ' +
      'достигает достигла достижение доступа доступен дочерей драма драматический древнегреческий древнегреческой ' +
      'древней древние древний древних дрезден дрездене другую дружбы ду-сул дуги дух духовное духовной дуэт ' +
      'дхармашастры дэвид дэвида ева евгения евгеньевич евр еврейская еврейский еврейского еврейства европа ' +
      'египта единиц единоборств единого единственная единственной единство ежегодного ежегодный екатерина елена ' +
      'елизавета елизаветы епархия епископов ереван ермолинский жан жана жанейро жанр железная железнодорожного ' +
      'желтого желтый женат женой женский женских женское живописи живший живых жилой жители житомирской жуков ' +
      'журналиста журналистики журналистка журналом заведующий завершении завершения завершил завершился зависит ' +
      'заводе заводом завоевала завоевали задач задача заключается заключения закона законодательный закону законы ' +
      'закрытия зал залив залива заменен замены заместителем заместителя замуж занимается занимала занимали заняла ' +
      'заняли занятия западнее западного западном западный записей запись заповедник запуска захвата захватил ' +
      'защитить защиту звание звания звук звуков здравоохранения зеландии земель землю земноводных знаком знамени ' +
      'знаменитых знания значимых значительное значительной значительные значительный золота золото золотов золотую ' +
      'золотые золотых зона зоопарк ибн ибо ивано-франковской ивановна ивата игоревич играет играть играют игровой ' +
      'игроков идей избежать избирателей избранный известными издавался издан издана изданный издатель издательства ' +
      'издательством изменение изображен изображений изобретатель израиль изучал изучение изучения изящных икэя ' +
      'ильич илья имели имена имеются имеющий имеющих император императорский императорского императорской ' +
      'императору иначе индийского индонезии инициализации институте инструментов интеллекта интервью интересов ' +
      'интересы иоанн иоганн иран иране иркутской ирл исключен исключительно искусстве искусственного испанию ' +
      'испанская испанской исполнении исполнения исполнила исполнили исполнительница использовал использовалась ' +
      'использовали использовались использовалось использовании использоваться используемая используемый ' +
      'исследование исследованиях исследователей истока историей историка исторически исторические историческое ' +
      'историческом источник источники источников источником исэ итальянских иудаизм йский кабинет казани казань ' +
      'казахский казахского казахской казни календаре календарь календарю калининском каменского камень камеры камня ' +
      'кампания кан канадская канадской канале карате кардинал карелии каролина карпентер карт карте картине картину ' +
      'карты карьера карьере кастилия каталоге категорий категория катера кафедральным кафедре кафедрой кафедры ' +
      'квадратных квартале квартета квебек квентин кемеровской кент керлингистка киев киева киевская километров ' +
      'кинематографа кинофестиваля кирг киче кишинев кладбища классах классу клетки клеток климов клубов ключ князей ' +
      'князем коалиции когда-либо когозес кода кодекс кожа коз количестве количеством коллегии колледжа коллектив ' +
      'коллектива коллекции коллекция колорадо колумбии колумбия колчака кольцо командной командовал командующий ' +
      'комбината комедии комедия комиссар коммерческих коммун коммуникации коммутаторов компанию компаниями ' +
      'комплекта композитора композиции компьютерной компьютерных конгрегации конгресс конде конец конечном конкакаф ' +
      'конкурс конкурсе коннектикут консервативной консерватории консерватория константина константинович констанция ' +
      'консул контактов контролем контроля конференция конфликта концентрации концертный концертов концу кораблей ' +
      'корабли корбин коренных корни королевский королевстве короткой короткометражный космических космического ' +
      'космической космос косово костанайской кох кпсс крайне крайней красная красновидово краснодарского красные ' +
      'красоты кратер кратный крепости крещение кривой кризис кристиан критиками крови круг крупная крупнейшая ' +
      'крупнейшей крупного крупной крупные крупным крупными крыло крыму ктор кубков кульсум культуре культурной ' +
      'культурных куполом куруш кхмер-кром лаборатории лагранжа лазурный ларье латвийский латвия лахуд легких ледюк ' +
      'лена ленина ленинской леон леони леонид лесах лесом лесу либретто лиг лидделл лидера лидеров ликвидации ' +
      'линейный линий лиона липецкой листьями литератор литературного литературной литовский лицензии личном лодок ' +
      'ломбардия лонгфорд лондона лондонского лотарингия лотереи лоу луганской луис лучшее лучшим львов львове ' +
      'льевич льский льська любовь магазинов магазины майами майдана майкла майор майя македонии македонского макс ' +
      'макса максимальная максимович мали мало малое малые мальвазия мантии манчестер марийская марийской марки ' +
      'марсей мартин мартина маршрут масса массачусетс массив массовое массы математики материал материалы матерью ' +
      'машин медалей медицине медицинского медицины международном международные международными мексика мексиканский ' +
      'мелкие мелодрама мероприятия мертвого мертвый местность месторождение месторождения месту металла методов ' +
      'метрополитена механизм мехико меценат мечети мечеть мид микки мин минимум министерство министром минск ' +
      'минской минут минье мировая мировых мис мисс митрополит михаила михайловна мичиган мкм младшего млекопитающих ' +
      'мнению мнения многоборье многократный многолетнее многочисленными многочисленных мобильных мов мович моделей ' +
      'молдавии молекулы молодежная молодых монастыре монашестве монг монголии морем москву московский мощность ' +
      'мужская мужских мужского музеев музыкальная музыкального музыкальное музыке музыку мультипликационный ' +
      'мультфильм муниципалитете муниципальных мфа мыс мыса мэр мэра мюнхен наблюдается набор набором навигации ' +
      'награда награду награждена награждения надпись наездников назвал названиями назначения назначил называемая ' +
      'называемых называлась назывался называть называются наибольшее наименование найдены наката наконец нан ' +
      'нападающего написана написанный направлений напрямую народных насекомые населением населенного наследие ' +
      'наследство настолько настоящая насчитывает насчитывается насчитывалось наталья науке научного научное ' +
      'находились находилось находящихся наций национальности национальность национальным национальных начались ' +
      'начинающийся неба небольшая небольших невисокосный негативные независимо неизвестна неизвестны некоммерческая ' +
      'некоторым немецких немногих немного немцев немцы необходимости неоднократно неожиданно неподалеку нередко ' +
      'нефти нидерландах нидерландская нидерланды нидзе нижнего нижнее нижней нижний низким низовьях николаем ' +
      'николас нка нквд нобелевской нова новом новоселье новосибирской новости новотроевка новую новым новыми ног ' +
      'ногами номеров номинаций номинирован номинирована норвежский нортфилд носил носит ночь нумерации нфл оао ' +
      'обе обелиск обеспечение обеспечивает обитает обитания обитают обладает обладателем обладают облако областью ' +
      'обмена обнаружены обозначается обозначение оборудования образовании образованию образованная образовано ' +
      'образуют обращения обсерватория общем общественного общественное общественной общие общий общим общих объекта ' +
      'объектом объекты объявил объявила объявления обязанности оглы огня одежды одесса одесской одиночная одних ' +
      'одному озере озу оказалась оказались оказывает океане оккупации окленд окна околозвездный окончании окраине ' +
      'окружающей октябрьской оле олегович омской онтарио оон опалев операционная операционной описание описывает ' +
      'определения определенное определенной определяет опубликовал опубликован опубликована опубликовано ' +
      'опубликованы опус опыт органа организаторов организацией организациями организма органист орденами орегон ' +
      'оригинальный оркестра оркестром осадков освобождения осетинского османской основал основанное основанной ' +
      'основателем основателя основного основное основой основоположников основы особей особенностей особенности ' +
      'особо особой особый оставалась оставались оставить остальных остатки осуществляет отбора отборочном ' +
      'ответственности отдела отделения отделом отдельного отдельной отдельные отдельный отказался открытия открытой ' +
      'открытым отличаются отличия отметить отмечается отмечены относят отношение отношению отношениях отражает ' +
      'отставку отсутствие отсутствуют оттенки отцу официальной оценка оценки очков ошибок пабло падения пак палате ' +
      'палату палеонтолог палл памятников памятником панамериканских папой пара парагвайский паралимпийских паре ' +
      'парижской паркер парламент парламентские парламентских парсеков партией партизан партию пары паскарелла ' +
      'патриархата патрик пгт пекине пензенской пенсильвания первоначальное первыми перевод переводится переворота ' +
      'передан передачи переименован переменная пересекает переход перешла периоде перми песней петро петроград ' +
      'петросянц пехоты печати печать печени пещеры пике пиренеи писателем письма письменности питания план плана ' +
      'планировалось пластинка платформ платформе плей-офф племен племя племянник плен плотина по-видимому побед ' +
      'победил победителей победители победы поведения поверхность повествование повествует повесть повет поводу ' +
      'поворачивает повят погиб погибли погибших подводная подводных подготовке подготовки поддерживает поддержке ' +
      'поддержки поджи подземных подписал подписи подразделение подразделения подчинен подчинения поединка поединок ' +
      'поезда пожар позволило позволяют позднего позднем позицию показ показал показан покемон покинул поколение ' +
      'поколения полет политика политике политику политического полного полнометражный полномочный половина ' +
      'положении полтавская полтавской полуостров получают получив получивший получило пользователя пользу ' +
      'пользуются польских поля поляна помещении помощник помощь помпиньян понятие попал попель попо попов ' +
      'популярности популярность популярностью популярный попытки поражение пород порода породу порядке порядок ' +
      'посвятил посвящен посвященный посвященных поселке последним последних последовали последующие посмертно ' +
      'посола посоле посредством постановке постановлением постепенно постоянным построения построенная построенный ' +
      'построено построил постройки посту поступил потерял похода похожие почтовых поэма поэмы поэта поэтов ' +
      'появилась появилось появлением появления появляется появляются правах правая правды правил правила правителей ' +
      'правитель правителя правление правящей прага праге прагматизма превышает преданию предков предложений ' +
      'предложил предмет предметом предполагается предполагалось предприятий представителем представительства ' +
      'представление представляла предшествовал предыдущего предыдущих преемником прежнее президентских прелат ' +
      'премьер-лиги премьер-министра преподавал престола преступления префектуре префектуры привалово привел привела ' +
      'приводит приводится приднестровье приднестровья приз признание призы приказ приказал приказу приложений ' +
      'применения применяют принадлежал принадлежали принадлежащий принимавшее принимала принимали принимают принц ' +
      'принципу принят принять приобрела природный прирост присвоено притоков прихода причине пришлось прованс ' +
      'проведен проведение проведено провести программе программу продаж продажу продлен продолжает продолжал ' +
      'продолжения продукта продукты продукции проекты проживает прозвище произведениях производителей ' +
      'производительности производится производстве производственных произношение произошедшая произошел произошла ' +
      'происходил происходило прокате пролив промышленных пророка просвещения проспект противника противостояние ' +
      'протока протокол прототип протяженность профессором проходила проходят процессоров прочность прошло прошлого ' +
      'пскова птица публикации пункта пунктах пустыни путать путешествие пушкина пытался пьер пьетро пятна пятой ' +
      'раав работавший работами работах рабочего рабочей равновесия разведки развитием развитии разворачивается ' +
      'раздел разделена разделение различия различного различным размер размеров размеры разновидность разное ' +
      'разными разработан разработана разработка разработке разработчиков районы ранкина раннего раннее раннем ' +
      'ранние распада располагавшееся располагалась располагаются распространена распространения распространенный ' +
      'распространены распространяется рассказ рассказывает растительного ратных реакции реализации реальности ' +
      'реальных ребенка революционер регби регбист регионах регионов регулярно редактором реестр режим режима режиме ' +
      'резерва резко резолюции результатам результатов рейн рейсы рейтинг рекой религии религиозной религиозные ' +
      'религиозный религиозных релиз реон республиканской республикой республику ресторан референдум референдума ' +
      'речь решением решил рига римско-католической римского рио-де риу-гранди ричард ричарда робби рова рович ' +
      'ровненской родила родом родословной роду рок-группа ролон ролями ролях романе рославль россией российские ' +
      'российским российское рост ростовского ростовской рский руаири руд руины рук руки руководителей руководителем ' +
      'руководство румынский русло русским русское ручей рынка рынке рынок рэнди рэпера сада сайте саксаганский ' +
      'саксония сальви самарской самки самоа самок самолета самолетов самом самостоятельно самцов самые сан-паулу ' +
      'сан-франциско санкт-петербургского санкт-петербургской сантьяго сарду сахалин сбора сборнике сборных сведений ' +
      'сведения свердловская света свидетельствует свидригайло свободным свободу свободы своему связан связанные ' +
      'связаны связей связь святая священнослужитель северное северном северо-восток северо-восточнее седьмой сей ' +
      'сейма секретарем сектора сельских сельскохозяйственных семен семенович сената сербский сервер сергея серебро ' +
      'серебряную серебряные сержант сериале серого сестры сибири сиднее сиквел силу символ символов символом сирии ' +
      'системах системой сити ситуации ситуация сих сиэтл сказки скопления скородумки скорости скота скрещивания ' +
      'скульптор славян следствие следующих слишком слияния словакии словам словами словарь словацкий слову сложной ' +
      'сложных слой служба службу служит случаев случай сменил смерть смешанных сми смит смита смогли снг снизу ' +
      'собором собрании собраний собственно собственности собственную собственные собственный собственных событиях ' +
      'сов совершил совете советов советское советском совместное совместной совокупность современников содержания ' +
      'содержат содружества соединений соединения соединенного соединяет создали создании созданных создано ' +
      'создателем создатель создать созывов сокр сокращенно солнечной сольный сон сообщения сооружения соотношение ' +
      'соседних составил составили составило составлял составляли состоял состояла состояло состоялось состояние ' +
      'состоянии состоящая состоящий сотрудников сотрудничества сотрудничестве софья сохранения сохранить ' +
      'сохраняется социалистической социального социальный социологии сочи сочинения союзе специализирующаяся ' +
      'специалисты специального специальной специальные специальных списание списка спора спортивная спортивного ' +
      'спортивной спортивные спортивных спортсмен спортсменка спортсменов спортсмены способен способность способом ' +
      'справедливости спущен сражения средневекового среднее средние средний средних средствами ссылки ставшая ' +
      'стадии стадия сталин сталина стамбул стандарта стандартов стандарты станет станислав становится станций ' +
      'станциями старейших старого старт старшего старшей старшим старшина старших статей статский статусе статье ' +
      'ствола стены степан стивен стилем стихи стокгольм столицей сторон сторонник сторонниками страной страну ' +
      'стратегии стрелковая стрелок стремится строчку структура структуры студенческий студией студийного студийных ' +
      'стэнли субрегион суворова судна судов сумме сумская сумской супермена супруга сути суток существенно ' +
      'существовавшее существование сфере сформирована схема сценарию сцене сцены считалась считалось считать ' +
      'считают съемки сыграли сыновей сыновья сюжета тадж таджикистана таиланде тайный такими такт тамбовской тан ' +
      'тандыр-нана танец тани танк танка татарстана татьяна ташкент тбилиси тва творчества театральная театре тексты ' +
      'тел телеведущая телеведущий телевидении телеканал телесериале телескопа телефильм тело теме температуры ' +
      'темы теннесси теннисист теннисного теннисный теоретик теорию термометров термоприбор территориях техаса ' +
      'технического технология тигренок тираж титула титулярная тихого тич тобаго товаров толедо томаса томос тонн ' +
      'топ торговли торговый торонто точке точно траве трагедии традиционной традиционный транспорт трассе ' +
      'трассировка требований третье третьем третьим третью треугольник тридцать триевич триллер тропических трудов ' +
      'трудовой труды туманган туре туризма туркм туркменистана турцией турция тысячелетия тюрингия тяжелом тяжелый ' +
      'уайт убийца убит увеличение углерода удмуртии удостоен уезде узб узбекистана узбекский узла узлов узлы ' +
      'уильямом указом укреплений улиц улучшение умерла унаследовал университетов управлении управляет управлять ' +
      'управляющий упразднена упраздненное урала урочище уругвайский усадьба условий услуг услуги успеха установить ' +
      'установка установлена установлены установок устройств устройство уступил устьем утверждает утвержден ' +
      'участвовала участвовало участвует участию участке участки участника участок учебных ученик учеников ученые ' +
      'ученых учетных учетом учился учреждение учреждений факультет факультета фантастики фантастический фарс фатьма ' +
      'фауны федерация федора федоровна фестивале фигура фигурист физико-математических физических физическое ' +
      'филантроп филиал филипп филиппа филиппин филологических фильмом финала финальный финансов финансовой ' +
      'финансовых финская финский финской фирмой фирмы фифа флора флоренции флот флотилии фонд фоне форе форм ' +
      'формально формате формирование формой формула фортепиано фотограф фотографии фраза франжоли франкенштейн ' +
      'франкенштейна франс франсуа франц французских французском фрг фрегезия фрейман фридриха фронте функций ' +
      'функционер футбол футбола футбольных хакка халецкий хан характеризуется характерны харьковской хаэн хвост ' +
      'хельсинки херсонской химии химик химических хинди хип-хоп хит-параде хмельницкого ход хоккейной хорватия ' +
      'храма хранения хранится художеств художественной художественных художница хьюстон царство царь цвет цветов ' +
      'цветом цели цель целях центральная центральном центру церковной церковью цикла цин цусима цыган чана ' +
      'чарльз чарльза часовня частицы частями человеком челябинской чемодан черкасской черная черного черной черный ' +
      'черных четверти четвертого четырехкратный четырьмя чехов чехова чехословакия чеченской чешской чилийский чису ' +
      'членами чрезвычайный чув чуть шампань шаранта шасси шведская шведского швейцария шекспира шестой широкое ' +
      'широкой широком школ школу шлема шоссейный шотландского штаба штатах штурмовой эберштейн эгидой эдвард эдуард ' +
      'экипажа экологии экономического экране экраны экспедиции экспедиция экспериментов эксперт электронной элемент ' +
      'элемента элементами элементов элизабет эльзас эмили эмилия эндрю энергетики энергии энтони энциклопедии ' +
      'эпизод эпизодов эрик эссеист эстонский этап этапа этапах этапе этапов эфиопии эффектов юго-восток юго-запад ' +
      'юго-западнее югов южноафриканский южное южнокорейский южных юлианскому юнеско юниоров юридических юрия ' +
      'юрьевич юстиции явлений являлись являющаяся являющегося языковой японского ярослав яшково '),
    (Cost: 64; Words:
      'аарона абботт абдул-хамид абердин-ангусская абердин-ангусской абсолютного авиакомпанией авиалайнер авианосцев ' +
      'авиаперевозчиков авиационного авиационной авиационных авраам австралийская австралийские австралийских ' +
      'австралию австрийская австрийского австрийской автобусное автобусы автогонщик автомагистрали автомагистраль ' +
      'автоматически автоматической автомобилей автомобили автомобильной автомобильные автомобильных автомобиля ' +
      'автономии автономная автономное автономный авторитетных агар агафонково агент агента агентства агентством ' +
      'агломерации агостино аграрной аграрный агрессии агроном адам адамс адаптацией адаптации адаптация аддингтон ' +
      'аделаида аджина аджины адлер административном административную административных администратор администрация ' +
      'адмирала адриатического адыгейского ажене аза азан азербайджан азербайджанская азия академика академического ' +
      'академию аквариумов акватории аксессуары акта актером актерский актерского актеры активистка активная ' +
      'активное активной активностей активным актиния актрисы акции акций акшокы алави алан албании алгарве ' +
      'алгонкинской алгоритмов але александрии александрия александровна александровский александром алексеевка ален ' +
      'алехандро алжира алиса алкоголем алкогольная алкоголя алонсо алта алтайский алтарь алту-дору алту-траз ' +
      'алуксне алфавит аль аль-барли аль-биру аль-фараби альберт альберта альберто альбомы альбон альваров ' +
      'альгуасиль альманах альперс альтернативной альтернативный альтернативных альфо альфонсо альфреда альфредо ' +
      'альянс америка американка американские амплуа амстердам амстердама амурской амх ана анализ аналитической ' +
      'аналог аналогии аналогичным аналогов аналогом анато анатом английским английских англоязычная анголы ангулема ' +
      'андалусии андалусия андерс андерсон андр андреа андреас андрею андроид ани анимационного анимационный ' +
      'анимационных аниме-сериал анисифоров анита анода аномалии аномалия анонс ансамбль антарктики антверпен ' +
      'антикайнен антиклинорий антисептики античности античные антоний антонович антракт аншан апартаментов ' +
      'апокалипсис апостол апостолов апостольская апостольской аппарата аппаратов аппликатор арабские арабских ' +
      'арабской аравии араг арагон арагона арагонский арагонского арагуая аралтобе аранжировщик арат арачиново ' +
      'арбитражного арбитром аргентина аргентине аргументации ардханаришвары ареал ареала арена арендал ареной ' +
      'арестовывался аризона аристократка аркадия арканзас арктики аркхем армази армейского арменией армий ' +
      'армянского армянское арнштайн аро аронов арсений артаксеркса артиллерии артиллерийская артиллерийского ' +
      'артистов артисты артониевые артура артюшинская археолог археологии археологические археологический ' +
      'археологических археологического археологическом архив архивист архиепархии архиепархия архиепи архиепископа ' +
      'архимандрит архипелаг архипелага архитекторов архитектором архитектура архитектуре архитектурного ' +
      'архитектурные архитектурный архитектурных арьеж асар ассирийский ассоциацией ассоциаций ассоциацию астероида ' +
      'астрильд астровые астроном астронома астрономами астрофизической асунсьон атакующий атланта атлантические ' +
      'атлантического атлетик атомиздат атомная атомно-силовой атомного атташе аттика аудио афанасьевич афза афина ' +
      'афинах афинская африк африка африканских ахейского ахилла ахмад ашанинка ашурмамадов ашхабад аэродинамической ' +
      'аэропортов аэропорту аэрофлота аякс аятов баба баварским баварской баварскому багай баден-вюртемберг бадиа ' +
      'база базель базилика базилики базируется базирующийся базы байбек байес бакалавра бактерий баланканче балета ' +
      'балетмейстер балкан балонгбендо балтийского бальде банат банда банды банком барабанщик барабошкин баракальдо ' +
      'барбу бард бароды барокко баронесса баронов баронский барри барселоны бартелеми бархатную барьерами ' +
      'баскетболистка баскетболу баскетбольной баскетбольный басков басов бассейну басср баттиста бафталовский ' +
      'башкирии башкирская башни бег бега беддоу бездетным безумный бейкер бейкерлоо бейсболист бейтсон белка белков ' +
      'белой белокрылов белоруссия белоярский белоярского белые бен бенавенте бенг бенджамин бензиновый бенидорм ' +
      'бергамо бергзое бердов березовка беренгара берже берлинской бернхард бертольд берынды беспозвоночных ' +
      'бессарабии бессарабская бессарабской бессменный бестселлеров бесхвостые бесцветные бетона бетонный бетховен ' +
      'бефламот бефламота биатлонист биатлону библии библиограф библиотек библиотекой бизнесмен бизнесмена ' +
      'биктимирова билет билли бильжо бильтин бин биографий биографический биографического биография биолог ' +
      'биомеханика бирж биржевой битвой битву благов благоевград благоевградской благородных блаженного бланко блеск ' +
      'блеска ближайший ближайших ближнего ближнем ближних близкий близким близнецов близость блогер блока блоупайп ' +
      'блоха блэк блюд блюза бмэ боб бобе бобони бовио бог богами богатая богаты богатый богдана боги богов ' +
      'богослова богословия богоявленского богуславский боди боев боевого боевой боевым божество божией бозорг бои ' +
      'бойцов бойцовских болгарская болгарского болезней болеслав болет боливии боливия болота больницы большевиками ' +
      'большо бор бориса борисовна борисоглебского борисоглебском борисом боро боровичском борцага борцов борьба ' +
      'борьбой бостон ботаника бочки боях бпла бра бразилия бразильская брайан брак брака браке бранденбурга братан ' +
      'братиславе брату братьями браунинга бременер бренд бриансон бригада бриедис британии британские британским ' +
      'британскую британы брно бро бронзовая бронзовой бронзовую бронзу бросс бруклин бруно брэдбери брюс брюса ' +
      'брюссель брюхоногих буадромо буг будапешт буддийский будущего будущей будущем будущим будущих будюк бумаг ' +
      'буранчино бургундия бури бурхан буря бурятии бутусов бухарест бухарской бухты буша бхарат бхаратия бывших ' +
      'быстрый быта бьюкенен бэй бэйхай бэп бюджете бюджетное бюджетной бюллетеня бюст вааген вагонов важная важной ' +
      'важную важным вайтафон вакуумной вакуумных валенсия валенти валентина валентинович валин валлетта валов ' +
      'вандом ванкувере вануату вар варжа варианта вариантами вариантах вариантом вариацией варки варфоломей ' +
      'варшавка варьируют васил василия васильевича васхнил ватикана ващук вая введена введение ввел ввода вдова ' +
      'вдохновением вдохновлена ведал ведения ведется ведомств ведут ведущей ведущим веймар веках вела велаята вели ' +
      'великая великие великих великом великому велись величайший велогонка велогонки велогонщица венгерской ' +
      'венесуэла венето венецианская венецианский венецианского венская венского венской вены вера веревки ' +
      'вересковые вермахта верность вернуть веро верований вероисповедания вероятностей вероятность версий версиям ' +
      'версиях веру верфи верфях верхнее верхнем верховажском верховной верховный верховье верчелли верчеллоне ' +
      'вершин вершина вершине вершинин веры вес вестерн вестибюль вестибюля весьегонском ветвей ветвь ветеранов ' +
      'ветка ветряная вечеринка вечнозеленое веществ вещества вещество взаимодействий взаимодействия ' +
      'взаимодействовать взаимодействуют взаимоотношения взвода взгляд взгляды взрослого взрослые виа видеоигр ' +
      'видимой видимости видный видовое византийского визуальные визуальный википедии виконт викто виктории виктория ' +
      'викторовна вилаят вилла виллануэва виллем вильгельма вина винами винницкой виноград винограда винокур винс ' +
      'винтовки винчи вита виталий витебск витторф вице-премьер вичугском вишнево вкл включал включала включались ' +
      'включать включающее включающий включение включил вкуса владел владела владелец владели владельца владельцем ' +
      'владельцы владений владивосток владимиром владимирская владимирский владисла владислав влажным влажных ' +
      'влахова влияния влиятельным влович влчек вмещает вмещающем вна внба внес внесения внесены внесла внешнего ' +
      'внешнюю внимания внуком внутреннего внутренний внутренняя вобана вовсе водами водах воденникова ' +
      'водоизмещением водолея водоразделе водоснабжения водохранилища воевал военная военно-морского военнопленных ' +
      'военную военными вождя возведен возведена возвращение возвращения возвышается возвышение возвышенности ' +
      'возглавила возглавляла воздействием воздуха воздушный возможностей возможные возможным возможных вознесения ' +
      'возникает возникают возникла возникло возникновение возобновил возраста возрастом возрождение воин воинов ' +
      'воинская воинской войнах войневичи войско войти вокал вокала вокалист вокалистом вокзал вокзала волги ' +
      'волгоградского волейболист волейбольный воли воллей волна вологодская волод володарская володимир ' +
      'володимирович володин волостей волшебное вольной вольностей вольным вонг вооружение вооружении вооружения ' +
      'вооруженные вооруженный вооруженными вопросами воскресенский воскресенского воспоминания восприятие ' +
      'восприятия воспроизведения восстановлена восстановленный восто востоковед востоковедения восточное восточные ' +
      'вострецова восьмая впадают впадающая впадающей впадении впереди впечатление врага врагов врагом вратаря врача ' +
      'вращения вре временно временных вручение всадник всеволод всеволода всемирный всемирных всеобщего всеобщее ' +
      'всероссийской всесоюзного всея вслед встретились встретить встречах встрече вступила вська втб вторжение ' +
      'второму вудс вузов вулиця вулкан вулкана вулканический вулканов входа входившая входившее входивший входящая ' +
      'входящие входящих вцик выборами выборгского выборки выбрали выведен выведена вывода выглядит выдается ' +
      'выдающийся выдающихся выделен выделения выделены выделить выделяются вызвала вызванный вызывает выигравший ' +
      'выигрывали выигрыш вый вымер вымерший вымерших вымышленная вынуждена вынуждены выполнен выполнена выполнении ' +
      'выполнению выполнил выполнить выполняется выполнял выполняла выполняться выполняются выпускаемый выпускается ' +
      'выпускался выпускать выпуске выпуском выпустила выпустить выпущены вырезаны выручки высокий высоким высоких ' +
      'высоко высоком высокую высоты выставить выставка выставке выставлена выставочный выстрела выступавшие ' +
      'выступавших выступали выступают выступающая выступая выступление выступлениям выступлениями высшем высшим ' +
      'высыхает выходивший выходила выходить выходов выходцы выходы вычислений вычисления вычисленном вычислительной ' +
      'вычислительных вышедшая вышедшего выяснилось вьет вьетнам вьетнама вьетнаме вьюрковых вязьма вятская ' +
      'вячеславович габриэль габсбург гаврилино гаврилов гаврилович гагарина гагик гаевой газет газету газобетона ' +
      'газы гаити гайно галактике галерей галерею галиции галицкий галицкого галлии галло галлоуэй ганди гане ганса ' +
      'гань гаркавый гаронна гауя гаэде гаэтано гая гвадалахара гвардейская гватемалы гвинее гвинея ггц гданьска ' +
      'гевгелия гектаров гелия гель гемоглобина генерал-майора генеральное генератор генератора генерации генетик ' +
      'генетики геннадьевич генрихом географ географии географических географическое геологии геометрии георг георга ' +
      'геохимические гера геракл геральдика геральдики геральдику герасимов герасимович герба гербовник геркулес ' +
      'герман германией германию германский германской героиня героями герцогини герцогиня герцогства герцогством ' +
      'герцогу гершелем геры гес гетамедж гиг гигант гигантов гилгит гильдии гильермо гильзы гимнаст гимнастике ' +
      'гимнастка гипотеза гипотезы гитарист гитарные гитары главная главное главном главой глаз глазами глазков ' +
      'глебово гленна гликоген гликогенолиза гловацкий гловацкого глу глубиной глубины глубокой глухов глуховского ' +
      'глушицы глушко глюкозу глюконеогенеза гмине гмины гнева гнездо говение говорится говоров говоря говядина ' +
      'гоголя годам годо годовой гола голени голов голова головами головастики голове головного головоногих голос ' +
      'голоса голубинский голубой гонди гонкам гонки гонконге гонок горажде горения горец горизонта горнолыжному ' +
      'горном горному горные городами городец городка городские городским городско-сельская городскую городцы ' +
      'горсовета гору горький горьковской горького горячих госпитализирован гостей гости гостиницы государстве ' +
      'государственные государственным государством государству готовят гоянезия гояс гра гражданам граждане ' +
      'гражданские гражданский грамотности гранд-эст границах границей графике графики графику графине графиня ' +
      'графическая графический графическим графического графов графский графств графством гребного греко-римского ' +
      'грецию греческая греческие греческое греческом гри грибов грибы григорианском григория гробница гродненская ' +
      'гродненского гродно грозного громова грузинского грузинской грузия грузовая грузовой группами группировки ' +
      'групповом груффало грызунов грюйер гуандун гуанчжоу губернатора губернатором губерний губы гулда гуманитарных ' +
      'гумилева гун гурин гусарского гэри гюнтер дави давид давидович давыдова даг дагестан дакоты дальневосточного ' +
      'дальневосточный дальнейшего дальнейшее дальше дам дана даниил данило данилович даниловка дания данная данному ' +
      'данную данными даса дасу датируется датируются датой даточных датского дату даты дача двадцатый двенадцатый ' +
      'двенадцать двигатели двигателя движением движении движений движок двор дворце дворянские дворянских ' +
      'двоюродный двум двусторонние де-факто дебютировали девиз девиц девочки девушки действительности действиями ' +
      'действовало действовать действуют действующего действующие действующим действующими действующих декан ' +
      'декоративное делается делами деле делегатов делегации дели деловых делятся деметры демидовском ' +
      'демократическая демократических демократического демократию демократы демонов демонстрации денис деньгами ' +
      'деоксиса депутатом дер дервени дерева деревень деревню держав дерптское десятки десятков десятку десятый ' +
      'деталей детектива детективный детинца детская детского детское детской детстве детям дефицит деятельностью ' +
      'деятеля джа джаганнатха джазовый джакомо джалал-абадской джанго джей джейми джейн джеком джексон джем ' +
      'дженнифер джерси джефф джефферсон джи джимми джоан джонни джонсона джорджии джорджия джорджо джосс джоэниса ' +
      'джудит джун джунагадх дзе дзержинского дзержонюв дзерилли дзюдо дзюдоист дзюдоистка диа диалекта диалекты ' +
      'диаметром дианы диапазон диапазона диапазоне диас диаспоры дивизиона дивизионов диджей дизайнером дий ' +
      'дикинсон диктатуры дикун димитрова димопулос динамика динамической динозавров дионисий дипломатический ' +
      'дипломатической дирижеров диске диско дискуссии дисплейный диссертацию диссидент дистанциях дисциплин ' +
      'дисциплина дисциплинах дисциплины длине длиннее длинный длинным длины длительным длиться дмитрова дная днепра ' +
      'днепропетровская днепропетровской днк добавлен добавлением добавления добавлены добился доблесть добро ' +
      'добровольцев добыча добычи дов доверенное договором договору дождь дождя документального документальное ' +
      'документе долга долго долгое долголетия долей должностное долины долнени дольфини доля домашнего домашней ' +
      'домашние дометия домик доминиканский доминиканской дона донателло донского дополнительно дополнительного ' +
      'дополнительных допускается дордонь дореф доска досрочно достаточное достигнув достижением достоевского ' +
      'достоинство достопочтенного достопримечательностей достопримечательность достопримечательностью доступ ' +
      'доступна доу доходов доцент дочерью дочурка драгунских драматического драфте древесины древнее древнейших ' +
      'древнем древнерусский древнерусского древности дружбе дрю ду-норти ду-риу дубки дуглас дугласа дукат дулин ' +
      'дуная дуриф дурновка духи духов духовного духовных душан дуэта дуэтов дханапала дэвидом дэвис дяди дядя ' +
      'евангельских евге евдокимовка ево евреев евреем евреи евреинов еврейское евреями евро евровидение ' +
      'европарламента европейская европейские европейский европейским европейском европу египетская египетский ' +
      'единице единицы единичного единовременной единое единой единства единственного единственное единственном ' +
      'единый едят еж ежегодная ежегодное ежемесячный ежи екатери екатеринбург екатеринбурга екатеринбурге ' +
      'екатеринославская елизавете ель емкости емкость енгван енисея епархией епископом ереване еременко еретиков ' +
      'ермако ермаченко ершов естественная естественного естественной естественные естественных естествознания ефи ' +
      'ефимова ефимович ефимцево ефрейтор ефремов жак жан-жак жан-клод жанрах жанру жар желаний желая ' +
      'железнодорожник железнодорожный железную желоб жен женева женился женские женском жену женщиной жертвам живой ' +
      'живописцев животноводства животноводство животного живших жизнедеятельности жизненных жилого жилстрой жилья ' +
      'житель житие житии жития жогорку жозеф жозефа жорж жоффруа жский жуан жуков-златок журналисты журналов жуэ-ле ' +
      'жюри забайкальского забег забеги забегов забив забил заболевание заброшен заведения заведующая завершено ' +
      'зависимой зависимостей завоевания завоеваны заговоре загреб загребе загрузки загрязнения задания заданной ' +
      'задачей задействованы задние задонского зажигания заимствовано зайбт закавказье заканчивается заключении ' +
      'законов законодательное законодательством закрыт закрыта закрытой зала зале заливе заложен заложена заложил ' +
      'замена заменив заменил заменить заметно заметный заметных замка замужем замужества замыкание занесен ' +
      'занимавший занимаемой занималась занимающаяся занимающихся заняв занято занять западно-казахстанской западное ' +
      'западнорусской западным западных запасов запасы запах запахом записал записан записана записанная записанный ' +
      'записки записью запланирован заполнения запорожской запрещено запрос запруда запуск запущен заранее заре ' +
      'зарегистрирован зарегистрирована зарегистрированная зарегистрировано заречье зародыша зарубежной зарубежных ' +
      'заслуженная заставил застройки затвором захвачена захоронения зачастую зачетах защите защитил защищает ' +
      'защищал защищать заявил заявила звали звездной звездные звездообразования звезду звеньевой звонимир звука ' +
      'звуковых звучание зданием здоровьем зевса зеленая зеленые зеленый зеленых зем земледелие землетрясение ' +
      'земляных землях зендский зенит зеро зимбабве зимней зимография зимон златко злобинка злодеев змей знака ' +
      'знакомства знаменит знаменитого знаменских знаний знатного знатью значением значении значений значениями ' +
      'значимости значительных зов золотого золотое зон зондирования зоной зону зоолог зоологии зоологический ' +
      'зоопарке зоопарков зрелищность зрители зрителями ибраима иваки ивано иванов ивановича ивановская иванько ' +
      'ивасаки иватани играла играли играющий играя игровых игрой игрока игроком игру игуменом идее идентичности ' +
      'идею идеями идиш иерархии иерархию изабель избирался избирательный избирательных избрания избранные известное ' +
      'извилистое изгнание изд издаваемых издается издании изданий изданиями изданиях изданной издательстве ' +
      'издательство изделия излучения измене изменением изменении изменению изображает изображается изображением ' +
      'изображены изобразительного израилем израильских израильской изучающий иисуса иихф иконы икс илия иллирийцев ' +
      'иллюстратор ильи ильича ильф ильфа име имело имелось имение именуется имеющая имеющие имея императором ' +
      'империей империю импульс имущества имущество ингушетии индейские индейский индейских индейцев индивидуальной ' +
      'индивидуальном индивидуальных индийская индийской индийском индон индонезия индор-хоккею индустрии ' +
      'инженер-строитель инженерной инженером инжир инициативы инновационных иннокентием инок иностранном ' +
      'иностранные иностранный иноуэ инсбруке институтов институтом инструмент интернете интерпретации интертото ' +
      'интерфейс интерфейсов интерфейсы инфантерии информатики информационные информационных информацию информация ' +
      'инфраструктура инфраструктуры инцидент иные иным иными иньцяо иоанна иоанном иоганна иокогама ион иордании ' +
      'иосиф иосифа иосифович ипподром ипподрома ирака ираном иранская иранский ирина ирландией ирландия ирландская ' +
      'ирландской ископаемый ископаемых искусственно искусствовед искусством исл исла-дель ислам исламовед ' +
      'исламского исламской исландии испанское исполкома исполнение исполнителей исполнительного исполнительной ' +
      'исполняет исполняла исполняющий использовавшийся использована использовано используемого используемой ' +
      'используемые используя испытаний испытывает исследованиями исследователи исследователя исследователями ' +
      'исследовать ист-райдинг истины истмен истоки истоков историй историки историко-культурных историков ' +
      'историограф историографии историческим источникам истринский исход исходным исходя исчезнувшее италией италию ' +
      'итальянской итальянском иткара итякескус иудаизма ицштейн иштии-хем июню йович йозеф йошкар-ола йра йская ' +
      'кабинета кабинете кавалерии кавалерийская кавказ кавказа кавказская кавказское кавказской кадисия кадырова ' +
      'каждому каждую каждые каждых каза казаков казанская казанского казахстане казначейство казнен казсср каир кай ' +
      'какаду каким каких-либо какое-то какой-либо калао кале календаря калинин калининградской калининская ' +
      'калининский калифорнии калифорнийского калия калле калликрат калофиллум калушского калькулятор каменка ' +
      'каменные каменный каменных каменоломен каменский камер камергер камерный камерой ками камлупс камприани ' +
      'канадско-американский канадском канадскую канаду канала каналов канглунг кандидата кандидатуру канзас-сити ' +
      'каниаписко каннском канонического кантилевера кантри кантри-певца канцелярии канцлер канцлера канюк каня ' +
      'каору капелла капеллу капеллы каприе карагандинской карам карам-бея карасу каргопольском карданных ' +
      'кардинал-епископ кардинал-священник кардиналов карел карельской карен карибского каркаралинском карло карлом ' +
      'карлос карлоса карлсруэ каролине карта картин картинах карту каспаров каспийского кассовым кастамону кастилии ' +
      'кастилия-ла катал каталог каталония катании катар катаре катастрофы катер катеров катке кауфман каф ' +
      'кафедрального кафедральном кафедральный кафедру качество каштелян кашурко квадратов квазулу-натал ' +
      'квалификации квалификацию квалификация квантовой квартет квартете квартире квебека кевин кейп-фир кейта келер ' +
      'келли кельн кемеровская кеннеди кентукки кеолред керамику керлингист керлингу керчь кечуа киевские киевского ' +
      'километра километре ким кинга кинематограф киноакадемии киноактриса кинокритик кинооператор кинопродюсер ' +
      'кинотеатрах кинуренин кипра кипрский кир киргизии киргизский кири кирилловского киримизе киров кирова ' +
      'кировоградской кировская кировского кировском кирсарай кислорода кислородом кислота китайское китон кишкина ' +
      'кла клавдия клана кларенса классикой классификации классифицирует классицизма классический классического ' +
      'классической клеон клеоны клеопин клерк клетках клиента климат клип клостернойбург клубами клубе клубом клубы ' +
      'клэр ключей кндр книгой книжный кнопки княгини княжестве княжество коачелла ков коваленко кович ковлевич ' +
      'кодекса кодовое кодом козьмодемьянский колебания колеблется колеса количеству колледж колледже коллежский ' +
      'коллективом коллекционер коллекцию коллинз коломна колонии колоний колония колумбийская колумбийский колумбию ' +
      'кольца командами командиром командного командный командование командования командовать комарова комбинат ' +
      'комбинацию комдив комедийная комендант комет кометы комик комикса комиксы комины комиссара комиссией комиссию ' +
      'комитетов комитетом коммерческого коммуне коммунистическая коммунистический коммунистов коммуной коммутатор ' +
      'комнин комплексе комплектов композиторов композиций композицию компонент компонентов компоненты компьютерах ' +
      'компьютерного компьютерный компьютеров комсомольский конвенции конго конгрессов конечной конкретного ' +
      'конкурсов конна коннахта коннектикута коннор конрад консервативная консоло консорциумом константи ' +
      'константинополь константинопольской конституции конституция конструкции конструкций конструкция консу консула ' +
      'консулом контакт контракта контролировать конференций конференцию конфигурации конфликты конхобайр концепции ' +
      'концепция концерт концерта концерте концерты концлагерь концов кончины конькобежка конькобежному координаты ' +
      'коош копа копакабана копенгаген копии копий копья корабле кораблекрушение корабля корана корбеллини кордова ' +
      'корее кореи корень коринн коричневой корне корней корнелии корнелий коро короле королева королевская ' +
      'королевским королевских королевскую королевством королей короленко королю королями корона короны ' +
      'коростенского короткая короткий коротким коротких короткое корпе корпорацией корпорации корпусе коррупции ' +
      'корсика кортах коры косметическим космический космическим коста-рика костел кости кость кот-д котов которыми ' +
      'коул коулман кошелев коэффициенты кра краев краевед крайнего крайний кракеб краков кракове краль кранчар ' +
      'красноармеец краснодарский краснодубровский краснознаменной краснолесный красноярском красную кратера краткое ' +
      'краткой кратная краузе крахмала краю кредитных кременная крепи крепостных крест креста кресты крестьян ' +
      'крестьянин крестьянской кри кривая кризиса криминальный криптографических крис кристаллогидраты кристиана ' +
      'кристина кристофер крит крита критерием критика критике критикой кровообращения кровь кроу круга круглая ' +
      'кругу кружок крукшанка крупнейшего крупнейшее крупнейшие крупное крутое кры крыльев крылья крымская крымских ' +
      'крымскотатарский крыше ксения ксс кубинская кубинского кубы кудо кузнеца кузнецов кузнецова кукол кукольный ' +
      'кулашекхара кулашекхары кулико куликовского кулинарное культпросвет культу культур культурное культурный ' +
      'культурным культурой культуру кум куманьков купанга купец курган курдюмов куриальный курорт курс курская ' +
      'кусок куст кустарев кустарников кутаисская кутузова кутузовых кухней кухни кухню куцяк кушон куэнка кхмеры ' +
      'кчр кызы кырджалийской кэтрин кюсю ла-манча лааби лабораторией лавджоя лавкрафта лаврентия лавы лагерей ' +
      'лагеря лагуна ладюрнер лазаревич лайнер лам лама лан лангедок лангеншельд ландау ландо ландшафтный ланы ' +
      'лаптевых лапы ларионов ларри латина латинская латинское латинской лауреата лауреатом лая лбу лдпр левая леви ' +
      'левобережное левого левое левой левон легенда легендарный легенде легенды легион легкие легким легкоатлетов ' +
      'легкого легла легли леди лезг лейбла лейблах лейбористов лейбористской лейнингена лекс лекса лексики ' +
      'лексикографии лексикон лекции лен ленинграда ленинграде ленинградского ленинском лента ленты ленфильм леона ' +
      'леонардо леонидом леонтьевич леопольд лермонтова лесли лесная лесной лесном лесные лесов летать летия летнего ' +
      'летний летняя лето летописи летчик летчик-истребитель лефевр лех лечении лечения лешетицкого либерии ' +
      'либреттист ливана ливане ливии ливонии ливонского ливонской лигой лигу лидеру лидеры лиепайский ликвидирована ' +
      'ликвидировано лике лима лимпопо лин лингвист линдберг линера линз линию линиями линкольн линча лион лионе ' +
      'липовац лиссабон лист листкевич листок литве литература литературная литературные литературных литературу ' +
      'литовским литовском лифтов лихорадка лихуд лице лицензий личинки личинок личная личности личность личных ' +
      'лишения лла ллер ллойд лов ловибонд логических лодке лодки лок локальной локомотив локомотива лола ' +
      'ломоносовская лон лорд лоренцо лори лоуренсом лоцани лошадей лугальзагеси луганск луговое луза луиджи луиза ' +
      'луизианы луиса лука лукас луки луна луне луну лусио луч лучей лучеперых лучшего лучшему лучшими лыжник лыжным ' +
      'львова львович львовская львовский львовского льевна льная льница льный льшая льюис льюиса лья льям лэнг ' +
      'лэндер любарт любители любовь-морковь любого любое любой людвиг людвига людмила людовик люка люксембурга ' +
      'лютеранский лютора лягушками ляо ляпунов ляпунова мавритания маг магистра маглакелидзе магматических магнат ' +
      'магнето мадонны мадрида мадриде мажино мазво майк майка майна майне мак макаревич макаревский макарин макед ' +
      'македония маккаллион маккартни макронисос максаков макси максима максимально максимилиан максимом максимум ' +
      'малайзии малайск маленькой малина маллья малого малой малом малопольского малопольское малыгин малых ' +
      'мальвазии мальта мальты мамолаево манга мандата мандатов мандино мани манташев манхэттен манча мао мар ' +
      'марганца маргарита марго марен марийский марина маринетти марио марис маркиз марко маркой марни марок марокко ' +
      'марс марсель марти мару марч маршака маршал маршалл маршалловых маршалок маршруту масло маслом масс массиве ' +
      'массовая массово массовые массовым массой мастеров мастерские мастерской матвеевич матвей мате математика ' +
      'математике математическим математической материаловедения материалом материального материальных материковой ' +
      'материнской матида матки матрица маттео матчем мафией махачкала машиностроения машук мвт мгб мгу медальном ' +
      'медалями медведицы медиа медик медицинский медицинской медичи межгорной международное международную меженка ' +
      'меконга мексиканская мексиканские мексиканского мексиканской мел мелешино мелешкевич меллин меллон меловом ' +
      'мелодрамы мель мельница менеджер менеджмента меньшинств меньшинства меняется менять мера мерв мери ' +
      'мероприятий мерт мертвых мертл месопотамии мессель местам местами местечко местная местной местном местный ' +
      'местным местными месторождении месторождений метаданных метал-группы металлических металлов металлургии ' +
      'металлургический металлургического метанию метлайф-тауэр методом методы меттер механизма механизмы ' +
      'механик-водитель механики механическим механической мехмеда мец меч мигель мизо мика микроорганизмов ' +
      'микропроцессор микрорайон микрорайоне микроскоп микроскопа милана милиции миллера миллиардер миллион миллиона ' +
      'минас-жерайс миндер минеральные мини-альбом мини-альбома мини-сериал мини-сериала мини-сериале миниатюрные ' +
      'миннеаполис миннеаполиса минска минская минске минуту мирмицины мирного мирное мирович мировое мировом ' +
      'мировую мировые мировым миссии миссис миссисипи миссиссоги миссия миссури мистера митрополи митрополитом ' +
      'митрополию митчелл мифа михайлов михайловича михайловка михайловский миш мишель миэф миямото младенца младшим ' +
      'млиев мнение многими многоборьям многозначное многократная многократно многолетних многом многообразие ' +
      'многофункциональный многочисленны многочлена многочлены множестве мобильного могила могилы могущественных ' +
      'моделирование моделирования модельный модельным моделью моделями модификации модификация модули модуль модулю ' +
      'моды мозга мозель моисеевич моисеевская мокроусовском мокш молдавский молдавского молдавской молдовы молекул ' +
      'молекулярное молитв моллюсков молодежного молодежной молодежь молодого молодые молодым молота молочного ' +
      'молочной моментов моментом монархии монастырский монастырю монах монахиня монашеской монголов монета монеты ' +
      'монмуте монографий монреале монтана монтевидео монтиш монферрат мордехай мордовии морис моро морская морского ' +
      'морское морховского морэ моряк московских московском московскому моста моусон моховое моше мощи мощности ' +
      'мощностью моэн мтс муж мужа мужем мужиков мужском мужу музейных музыка музыкальном музыкальные музыкальными ' +
      'музыканта музыкантов музыканты музыковед музыкой муленберг мультсериал мультсериала муниципалитетов ' +
      'муниципальной мунна мур мура муса мустафа мусульман мухаммеда мухафазы мхаре мчс мыши мышково мэйде-вейл мэри ' +
      'мюзикл мюленберг мюнхене мягким мягкой мяса мясного мяч набережная набережной наблюдений набора набрав набрал ' +
      'навои нагаи нагасаки нагорный наградами награждению награжденных награждены нагрузки нагрузкой надежды ' +
      'надсемейства наживы назвали названии названию названиях названный названо названы назвать наземных назначение ' +
      'назначенный называемой называемые называет называл называлось называться наименования найден найденные ' +
      'накануне налево наличием наличии налогов нальди намибия намного нанесения наносятся наоборот наоми нападения ' +
      'написание написании написания написанного написанных написаны напитков напиток наполеона наполовину ' +
      'напоминает направлен направлениям направленных напряженность наравне нармада наро народно-освободительной ' +
      'народы нарушения наса насакино населению населенном насилия насколько наследника наследником наследовал ' +
      'наследственный наст настольных настоящего настоящий настоящим настройки наступает наступательная ' +
      'наступательной наступления насчитывало насчитывающий ната натрия натуралист нау науках научился научная ' +
      'научно-исследовательский научно-популярных научно-технической научную научным находившийся находиться находки ' +
      'находясь находят находящаяся находящееся находящейся находящийся нахождения нац национа националистическая ' +
      'национальное национальностей нацистской начав начальника начальников начальником начальные начинаются нашего ' +
      'наших нда ндровна неаполь неаполя небе небо небольшие небольшим небольшими небольшого небольшое небольшом ' +
      'небоскреб нева невель невеста невесты невзирая невисокосными невролог невский невского невшатель недавнего ' +
      'недель неделю недолго недостаточностью неергор нежели нежин независимого независимой независимые независимый ' +
      'независимым независимых незадолго нейтрино некогда некоммерческой некоторой некоторыми немедленному немецкие ' +
      'немецким немецкими немецком немой немом немцами ненадолго ненаселенному необходимое необходимость необходимые ' +
      'необходимым неопределенный непосредственное непосредственной нептуния нери нес несет нескольким несслер ' +
      'нестор неудачно нефритового нефтяного нефтяное нечаев нидерландского нижегородская нижнесилезское нижние ' +
      'низамов низкие низкий низкой низменности ника никаких никифор николаева николаевна николаевская николаевского ' +
      'николаевской никольский никольское нила нилотов нин нина нный нобелевская новгород новгородская новка ' +
      'новна ново новогодний новозеландский новоселки новоселовский новосибирске новостей номинант номинантов ' +
      'номинацию норвегия норвежских нордена нормальным нормандия нормативных нормы носили ноулз ночной нпо нра нсо ' +
      'нужд нукус нунциатура нунций нури нынешнее нынешней нынешний нынешних нью-брансуик нью-гэмпшир нью-йорка ' +
      'нью-йоркского нью-мексико нэнси нюксенском о-де оаэ обанкротилась обвинен обвинения обеспечением обеспечению ' +
      'обещает обзоры обитающих обладателей обладательница обмен обменное обнаружен обнаружена обнаружения обнаружил ' +
      'обновление обновления обо обозначает обозначать обозначающая обоих оболенского оболочка оболочки оборона ' +
      'обороне оборонительная оборонительные оборонительных оборону оборот оборота обосновался обработка обработке ' +
      'образа образец образовался образованием образований образованной образовательных образуется образующаяся ' +
      'образцов образцом образцы обратил обратно обратную обращаться обращение обращением обращении обретения обряд ' +
      'обряды обслуживает обслуживанию обслуживания обстановке обстоятельств обстоятельствах обсуждения обучающихся ' +
      'обучение общении обществ общественно-политический общественности общественные общественных обществом обществу ' +
      'общеупотребительное общиной объединенная объединенного объединенное объединенной объединенные объединенных ' +
      'объединить объединяет объектам объектами объеме объявили объявлено объясняет объясняется объячево обычные ' +
      'обычный обычных обязанностей овальное овец оводы овьедо огнем огонь ограничений ограничения ограниченная ' +
      'ограниченным ограничивается одежду одержала одержать одессе одессы одинаково одиннадцать однажды одноатомными ' +
      'одновременных однодневной одноименная одноименное одноименных одобрения ожидания озерами озером ознаменовал ' +
      'оказал оказало оказалось оказывается окаменелости океании окончательно окрестностей окрестности окружении ' +
      'окружной октябрьского олега оледенение олимпиад олимпиаде олимпийская олимпийским олимпийской олимпийском ' +
      'ольга ольги ольшанский омагуа омир омон омского онежского онлайн оопт оперативной оператор оператора ' +
      'оператором операций операционных операцию опере опередив оперения оперный описал описанию описанных описано ' +
      'описать описывается описывают оплодотворения ополчения опорного опорный опочецком определен определение ' +
      'определенного определенную определенные определенный определенных определили определить определялись ' +
      'оптимизации оптических оптического оптической опубликованная опубликованной опубликованном опубликованные ' +
      'опубликованных опустевшая опции опытных орбитальной орбитальный органами организатора организацию ' +
      'организациях организме организмов организмы организована организовать органическое органом органы орел ' +
      'оригинальная оригинального оригинальных ориентацией ориентированию орла орлова орловка орловская орошаются ' +
      'ору орудие орудий орудия оружие орфит орхидные осада осака освещение освобожден освобождению освобожденный ' +
      'освоения осет осетия оси осло османская османский оснащен основала основанного основанными основоположник ' +
      'основоположником особая особенного особенность особенностью особи особняк особого особые особым оставалось ' +
      'оставался оставшихся остались осталось остальное остальными остане останки остановка остановки остановочный ' +
      'остаток остаться остаются островами островом осужден осуществляются отборочный отвергает отверстие ' +
      'ответвление ответственная ответственный отдал отдаленных отдан отдел отделение отдельное отдельную отделяет ' +
      'отдыха отель отечественного отзыв отзывов отказаться откладывают отклонен отклонения открывается открывал ' +
      'открытие открытием открытого открытое открытых отличалась отличающийся отличием отличился отложениях отмене ' +
      'отменен отменено отметке отмечает отмечен отмечено относительного относиться относящиеся относящийся ' +
      'относящихся отношении отношениям отныне отозваны отпечаток отправился отправлен отраслей отрасли отрасль ' +
      'отрезок отрывок отряд отрядов отряды отставке отсутствием отсутствии отсутствия оттер-тейл отцов отъезжее ' +
      'оф-йоркшир офисное офисы офицеров официального официальное официальном официальные официальных охватывает ' +
      'охлаждением охлаждения охота охотники охоты охрана охране охраной оценена оценивается оценкам оценке оценку ' +
      'очередным очерков очка очки очкин ошибками ошской павла павлом падение паигк пакенэм пакета пакеты пакистан ' +
      'пакистана пакистане пакистаном пала палат палата палатка палаццо палеоцена палестин палестины паломничество ' +
      'пальчатокоренник памплона памятника памятники панамский панк-рок пансион пао папская папуа пар парагвая ' +
      'парадокс парадокса параллакса параллельно парвати парижский парижском парке парковая парламенте парных ' +
      'партизанских партизанского партизанское партийных партиями партнерства пару пасадина паспорт пассажиров ' +
      'пассажирский пассажирских пассажиры пастернака пасхи патриарх патриаршей патрон патронатом пауков паула паулу ' +
      'пауль пауля пафос паша пво певца педагогики педагогического педро пейзажей пейзажист пение пентагона ' +
      'пентекост пер первенство первомайский первомайского первому первооткрыватель пере перевал перевода переводом ' +
      'переводчица перевозки переговоры передавать передает передал передала передана переданы передача передаче ' +
      'передачу переднего передней передний передовик переезда переехала пережил пережила переизбран переиздан ' +
      'переименовали переименована перейра переменные переменных перемешивается перенес перенесен перенесена ' +
      'перепончатокрылые перерыва перерывами пересечении пересечения перестроен перехода переходить перечислены ' +
      'перешли периодически периодом периоду периоды пермская пермский пермской пермь пернамбуку перо персиды ' +
      'персонажи персонала персональных перт пес песнь песчаной петар петербургский петербургского петербургской ' +
      'петре петровича петрозаводск петрозаводского петропавловский петрушин пехотного печатного печень печи печь ' +
      'пещера пианино пидне пик пикильякта пиковой пиксел пилот пионер пир пирса писавший писатели писательницы ' +
      'писем письменного питание питаются питером пищевой пищи пищу плавание плавании плаванию плавания пламени ' +
      'пламя плане планет планета планеты планировал планирования планируется планов плановый плану пластина ' +
      'платиновый платформа племенного племенной племянником пленку пловец пловчиха плоская плоскости плотности ' +
      'плохо площадей плюю пмр пневматофор пневматофоры пнр по-прежнему по-разному побег победила победителю ' +
      'победителя победителям победить поваренной поведение повестей повета повреждения повсеместно повстанцев ' +
      'повышения повышенной погадаев погашения погибло погибшего поговорим погореловское пограничный пограничных ' +
      'погребения подал подарок подаче подачи подвиг подвида подводные подвысоцкая подгать поддержал поддержали ' +
      'поддержания поддерживали поддерживать поддерживают подключения подлинные подляское подобная подобно подобные ' +
      'подольский подольского подольской подотряда подписали подписан подразделений подробно подробностей ' +
      'подробности подсемейство подтверждается подтверждение подтверждения подтверждено подходе подчинении ' +
      'подчиненных подъелки поединке поездами поездов пожаловать пожара пожаров позволил позволила позволили ' +
      'позволяющий поздней поздний поздних позиция познания поиск поиска поисках показа показала показало показана ' +
      'показать показывает показывают покидает покинули покинуть поклонников покончить покрова покровском покрыты ' +
      'покупателя полагают поланец полгода полевые полезно полезных полем полемика полизоидис полина политбюро ' +
      'политехнического политические политическим политическими политическое политическую политолог полицией полков ' +
      'полковником полководец полная полной полномочий полномочия полноформатный полноценный полным половиной ' +
      'половину полового половых положением положительно положительные полоса полости полосы полу полужесткокрылых ' +
      'полулегкой полуострове полусредней полутора полуфинал полуфинале получает получается получать полученной ' +
      'полученные полученный полученным полученных полушария поль пользовались пользователей пользователю полька ' +
      'польское польском полярных померания поместий помещениях помогает помогло помощником понижение понимается ' +
      'понимании понимания понятия понять поп-группа поп-группы попадает попали попасть популярен популярного ' +
      'популярной популярным попытался попытка попытке поражения порноактриса породами породах порселли порта ' +
      'портирована портов портовый портретист порту португальская португальский португальского поручено посадки ' +
      'посадку посвящена посвящение посвящены посева поселений поселению поселился поселков поселкового поселком ' +
      'посетил последователей последовательно последовательности последствий последствия последующих послом послужил ' +
      'послужила посольства посольство поссовета поста поставил поставленная поставленный постановка постановки ' +
      'постановление постоянная постоянно постоянное построенное построенных построены построили построить постройке ' +
      'постройку поступление посты посуды потенциал потенциалом потенциальная потери потерпела потерь потеря потеряв ' +
      'потеряла потоком потомки потомок потомственный потребление потребления походе похож похожая похоронена почве ' +
      'почета почетного починковском почитаются почто почтовая почтовой почтовые пошехонском поэт-песенник появление ' +
      'пояс правам правивших правилам правилами правильнее правительств правительству правнук правовед правовой ' +
      'правой православная православных праву правым правых пражской праздника празднования празднуется празеодима ' +
      'практике практики практическое практической пребывания превратилась пред предварительно предварительным ' +
      'предводительством предложена предложению предложения предложено предметов предназначен предназначена ' +
      'предназначение предназначенная предназначенного предназначенное предназначенный предназначенных предназначены ' +
      'предоставляет предотвратить предотвращения предполагает предполагают предположение предпочитали предприятием ' +
      'предприятия представил представительница представителя представителями представить представленные ' +
      'представленный представлявшая представляли представлять представляющая представляющий представляющих ' +
      'предшественник предшественника предшественником предшествующих предыдущие предыдущий предыдущими преемник ' +
      'прежним прежних президентов президентские президенту президенты президиума преимущества преимущество ' +
      'преимуществом прекращению премией премьер-лиге премьер-министром премьерный преобладает преобладающая ' +
      'преобразован преобразования преобразовано препараты преподавателем преподается преподобных пресли ' +
      'пресноводное прессы престол престолов преступной преступности претендентов претерпел прету префект ' +
      'приближение приближении приближенный прибора приборов приборостроения прибрежной прибрежных прибыл прибыли ' +
      'приведен привели привести привидениями привлек привлекла привлечением привлечь приводятся приговорен ' +
      'приготовления придают придворной приднестровской приезжают прием приемник приемы призвали призерка призеров ' +
      'призером признаки признаков признала признана признания признанных признаны признают призрак призыв приказом ' +
      'прикладной приключение приключения приключениях приладожье прилегающие приложения приложениями применительно ' +
      'применяются примере примером примечания примечателен приморская приморский приморского приморском приморья ' +
      'принадлежности принадлежность принес принимать принца принцем принцессы принцип принципах принципы приняла ' +
      'приняло принята принятие приобрел приобрели приостановлена природе природного природных присваивается ' +
      'присвоен присоединен присоединения присоединилась присоединиться приспособление прист приставки присуждается ' +
      'присуждена присутствие присутствии присутствует присутствуют присциллиана притока притоки притоком приходится ' +
      'приходской причин причинам причиной пришелся пришло проблемам проблемах проблемой провалилась прованса ' +
      'проведена проведении проведению проведенная проведенное проведенной проведенные проведенных проведены проведя ' +
      'провела провели проветривания проводил проводила проводилось проводить проводят проводящегося проголосовали ' +
      'программное программной программным программных программой прогресс прогрессивный продаваемых продается ' +
      'продаже продажи продана продано продвижения продемонстрировал продолжала продолжали продолжают продолжении ' +
      'продолжил продолжили продолжительной продолжительность продолжительных продукт продуктах продукцию продукция ' +
      'продюсерами проекте проектом проживали проживания проживают проживающие проживающий прожили прозвищем ' +
      'прозвищу прозе проиграл проиграла произведен производителем производитель производителя произошедшего ' +
      'произошедшее произошедшие произошедший произрастают происходили происходят происходящее происхождении пройти ' +
      'прокатом прокофьева прокуратуры прокурор прокурора пролегает пролива промышленная промышленник промышленного ' +
      'промышленное промышленной промышленность пропаганда пропаганды просветитель прославился проспекта ' +
      'простирается пространстве пространственной пространство простые простым просуществовал просят протектората ' +
      'протеста противодействие протокола протоколу прототипов прототипом протяженностью профессии профессионалов ' +
      'профессиональной профессиональную профессиональные профессиональным профессиональных профессора профиль ' +
      'профсоюзного профсоюзный профсоюзы проходивший проходящая проходящий процессом процессоры процессы прочее ' +
      'прочие прочих пруд пруссия прусского прыгун прыжках псевдонимами психолог психологических псков псковская ' +
      'псковского псковском птицы птолемея пту пуату пуатье публикаций публикация публиковал публиковался публикует ' +
      'публичный пулково пунктом пустыне путей путешественник путешествия пухын пуччини пушечный пушки пуэльче ' +
      'пфальц пфальца пфальцграф пфальцского пытается пьемонт пьера пьес пьесах пьесе пьесы пэн-цзу пэрства пятен ' +
      'пятикратный пятого пятым пятью раб рабина работающие работающий работника работников рабочий раввин равенства ' +
      'равна равнина равнине равнины равных ради радиостанция радости разбита разведение разведчик разведывательного ' +
      'развивается разводят разгрома разгромом разделе разделен разделения разделены разделяют различаются размерами ' +
      'размером размеру размещается размещаются размещения разница разновидности разнообразие разнообразные разность ' +
      'разным разогреве разработанные разработаны разработку разработчик разрешения разрушена разрушения разрядное ' +
      'разрядов разу разыграно разыграны разыгрывались райцентра рака ракет ракетка ракетные ралли рамон ранг ранге ' +
      'ранней ранним ранняя рао раскол раскопки раскопок раскрывает расмус распознавания располагалось располагался ' +
      'располагаться расположенного расположенные распоряжения распределения распределенных распространенная ' +
      'распространенное распространенной распространенных распространять рассказа рассказе рассказу рассказчик ' +
      'рассказы рассказывается рассказывающий расследование рассматривается рассматривались расстрелян рассчитан ' +
      'растворы растворяется растет растительностью растут расхн расход расчетов расширение расширенной расширил ' +
      'расшифровывается раунд раунда рафах рафаэль ргб ргиевич ргий рдович реакций реакцию реализован реализует ' +
      'реалити-шоу реального реальном реальные реввоенсовета революционного революционных регат регаты регенерации ' +
      'регина региональной региональном региональный региону регионы регистрации регистрируют регулировании ' +
      'регулирования регулярных ред редакцией редакция реестра реже режимом режиссеров режиссерской резерв ' +
      'резерваций резервация резиденцией резня рей реймонд реймсе рейн-вестфалия рейнланд-пфальц рейтинга рейхстага ' +
      'реклама рекламы реконструкции реконструкция рекордом рекордсмен религиовед религиозного религиозными религия ' +
      'релиза релизами реликвий рельеф ремесла рената рендеринга рене рено репертуар репликант репрессий рес ' +
      'республик рестлер рестлеров рестлинга ресторанов ресурсы рефери реформ рецензенты рецепт рецептор речного ' +
      'решении решению решили риге риги рикардо рима римлян римская римский-корсаков ринг ринге рио рисованный рицца ' +
      'ричардом рия рки ркп рли рная рный робертом робот робота ровненского рог рогатого рогозиниха роде родеза ' +
      'родезии родину родины родион родной родным родоначальником родос родословная родственниками роды рождества ' +
      'роз роза роздражевский розово розы розыгрыше розыгрышем рок рок-музыкант рок-опера рока роккетто ролью рома ' +
      'романов романтическая рон рона ронкетти-монтевити рос рославльском рославля роспись российскими российском ' +
      'россию россман ростислав ростов-на ростовская росту роты роченсальмское рсдрп рси рская рта рубеже рубежом ' +
      'рудава рудна рудная рудных рудольф рука рукава рукавами руках руководителя руководить руководства рукой ' +
      'рукоположен рулевое румын румыния румынская румынской румынском руса русле русско-турецкой русско-японской ' +
      'руссо русь рут рух ручья рыбинск рыбинска рыбинского рыболовство рылько рымарук рынках рынков рыцарей рьевич ' +
      'рьевна рэй рэпер рядов рядовой ряду рязани рязанская рязанский рязань сааремаа савин савойе саги садов саду ' +
      'сай сайта сакси саксония-анхальт салон салоники сальвидиен салют самара самарская самарского самбист самбо ' +
      'самегрело-верхняя самими самолетом самолеты самопровозглашенной самосознания самостоятельной самоубийства ' +
      'самоубийц самоходная самую самцы самыми сан сан-диего сан-жозе сан-кассиано сан-мигель сан-фелипе санкции ' +
      'санкциями санскр сант-аньезе санта-ана санта-анны санта-аны санта-катарина санта-мария сантос сарагоса ' +
      'сараево саратове саратовская саратовского саргона сарджент сардо сары сау саудовской саундтрек сахненко саша ' +
      'сборника сборники сборников сборными сбросил свадьба сванетия сведениям свентокшиское свердловском свержение ' +
      'свете светлана свеча свечей свобод свободного свободное свободной свободном свободные свободный свойств ' +
      'свойства связанная связанный связывает связывают святилище святитель свято святым священного священномученик ' +
      'священных сгорания сгорела сдаться сделало северную северные северных северо-востока северо-запад ' +
      'северо-западном северск сегунде седан седмиезерной сезоном сейдж секретариата сексе сексуальной сектор секунд ' +
      'секции сел селами селекционер селения селом сельдевых сельдь сельская сельским сельскохозяйственная ' +
      'сельскохозяйственного сельскохозяйственной сельскохозяйственный сельсоветов сельсоветы семей семейным ' +
      'семействе семеновна семьей семью сен-годенс сен-пале сена сенатом сенаторов сенегала сенегальский сеннерборг ' +
      'сент-мор сентраль сеньор сепик серафим сербов сербохорв сербская сервера сервере серверов сервий сервис ' +
      'сервисе серво серг сергеевна сердца сердце сердце-обличитель серебра серебряная серебряной серией серийный ' +
      'серпинского серси сертификацию серы серьезное серьезной серьезные серьезных сестрой сетевого сетевой сетевыми ' +
      'сетей сетчатки сетях сибирской сибю сигизмунд сигналов сигрдривы сигурд сидней сизма сила силе сильва сильнее ' +
      'сильный сильным сильных символизирует символическую симон симона симонов симферополь симфонический сингапуре ' +
      'сингбури сингер синглов синглы синдром синклинорий синоним сирийский системами сиу ска сказке скала скалы ' +
      'скандал сквозь скипа складчатой склона склонах склоне склонов ско скончалась скоп скопление скопье скорее ' +
      'скоростью скот скотт скотта скрипки скульптора скульптур скульптура скульптурная слабее слабо слав слава ' +
      'славеноросский славой слегка след следовал следования следующего следующее следующем следующим следующую ' +
      'слезы сливки слободе словаре словацкой словен словении словом слога слое слоев сложившаяся сложные слои ' +
      'слонский слоя слоями служат службе служили случаем случайно случаю случая смайберт смартфон смвб смежных ' +
      'сменила смену смены смертной смех смешанного смешанные смещение смирно сможет смоленская смоленского смолярня ' +
      'сморгонском сморгонь сна снабжения снаружи снижает снижение снимался снк сноавэ сный снял сняли снялись снята ' +
      'снятия снято сняты снятых соавтор соавтора соавтором собирать собирают соблюдение соблюдения соборной собрав ' +
      'собрал собрались собрать собственного собственной собственном собственным собственными событие сове ' +
      'совершается совершал совершенно совершила совершили советом советские советским советскими советско-польской ' +
      'советскую советы совместимости совместительству совместного совместном совместным совокупности современному ' +
      'современную современным современными совхоза соглашение соглашения содействие содержал содержанием содержанию ' +
      'содержатся содержащая содержится соединении соединенные соединено соединитель соединяются создавался ' +
      'создавать создает создается созданием созданное созданной созданы создателей создателями создаются сознание ' +
      'соколов соколовский сокращается сокращение сокращенное солдатских солдаты солист солистка солнечная солнце ' +
      'солнцу соло соловьев солонина солсбери солью сона сонет сонеты сонник сообщает сообщается сообщество ' +
      'сооружений сооснователь соответствие соответствия соответствующих соперника соправитель сопрано ' +
      'сопровождается сопротивление сопутствующих соревновались соревнованием соревновании сорока сорокин сорта ' +
      'соседними составлен составлении составленный составлять состоявшей состоялись состояния состоят состоять ' +
      'состоящим состоящих сосуды сотен сотни сотрудниками сотрудничал сотрудничали софи софиполь софряково ' +
      'сохранение сохранившийся сохранившихся сохранилась сохранились сохранилось сохранился сохраняются ' +
      'социалистическая социальная социально-экономического социальной социальные сочетает сочинении сочинений ' +
      'союзмультфильм союзников союзных союзом спаривания спарта спартак спартакиады спасов спектакле спектакля ' +
      'спектра спектрального спектральному спенс специализировался специалистами специалистка специалистом ' +
      'специальная специальный специальным спиральная списки спитхилл спокан спорт спорте спортивное спортивному ' +
      'спортивным спортист спортсмена спортсменки спортсменок споры способностей способностью способны способов ' +
      'способствовала способствует справочников спринтерском спутника сравнения сравнивали сравнительно сравнить ' +
      'сражении сражений средиземном средиземноморских среднеазиатская средневековая средневековое средневековый ' +
      'средневековье среднюю средствах средство средством сринаук срока сроком срэ сская ставки ставропигийского ' +
      'ставропольского ставшего ставшей ставший ставших стадиона стадию стадиях стамбула стан стандартный ' +
      'стандартных станислава становилась становились становятся станцией старейшего старейшей старейший старейшим ' +
      'старой старом староста староство стартовал старшая старше старшему старшинству старым стасино статистике ' +
      'статистическим статистического статуса статуя статью сте стеатогепатит стебельчатобрюхие стебля стен степа ' +
      'степана степенью степной степях стефан стефана стефано сти стивена стилей стилизованно стихотворений ' +
      'стихотворения стоддарт стоимости сток стока стокгольме столетия столкновение сторм сторожевой сторона ' +
      'сторонами сторонники сторонников сторонних стоун стоянка странами страниц страсбург страха стрельбе ' +
      'стремилась стремясь строганов строгий строение строения строились строитель строительных строить строй строки ' +
      'строчки строя структуре структурой структуру стс студенец студенческом стульев ступинском стыке стыковые ' +
      'стюарт су-нуракси субботу субтропических субъекта сувениров суд судак суде судебной судом судьба судьбу ' +
      'судьбы судьей судьи сулейман султана сумел сумма суммарной сумы сун суперкубка супруги сура суркис сухих ' +
      'сухой сущем существенных существовавшей существовавших существовал существовала существовало существовании ' +
      'существовать существу сфера сформировался сформирован сформированная сформированный сформировано сформированы ' +
      'сфрю схем схеме сходство сцен сценариев сценарии сценариста сценаристом сценария сцену сципион счете счетной ' +
      'считает считал считала считаются считающийся съезд съезда съезде сыгран сыздыков сыр сычков ська сэйю сэки ' +
      'сэм сэмюэл сэра сюжет сюжеты сяо сяча таблице таблицы таврическая тагирбеков таджики таджикский таиланд ' +
      'таиланда тайдзи тайны тайск таком таксон такта такую тамбовская тандыр танкер танкового танковой танковых ' +
      'танца тарифной тарн тарту татарская тауро тацуюки твери тверь твз творчестве творчество театральное ' +
      'театральной театральные театральным театральных театров тед тез тейлор тейлора тейт текста текущего теле ' +
      'телевидению телевизионная телевизионный телевизионных телеканала телесериалах телу тель-авив тельшяйского ' +
      'темам тематике тематикой температура температурах температуре тему тенденцией тенденция тени теннисистка ' +
      'теннису теодор теолог теологии теорема теоретической теория теплице тепло тепловой тер тереза терехта термина ' +
      'терминатор терминов терновский тернопольской терпелевский территориальная территориальное территориальных ' +
      'территорией территорий тесные тесово тестирования техасских техасского техасцев техника технике технически ' +
      'технические техническое технологиях технопарк течением течению тиб тибетского тигра тимирязева тимоти тин ' +
      'типичный типов типовой типографии типом типоразмера типу тиража тирана тит тито титу титулов титулы ' +
      'титулярный тифлис тихобразов тихом тихомиров тихонович ткани ткачиков тное тнт тов товарищеских тович тоди ' +
      'тождество тойнби токарев толкование толкования толстого томай томмазо томми томов томом томпсон томск томская ' +
      'томского томской тонкой тонояма топлива топографической топологии тополя топонимов тор торгов торговая ' +
      'торговец торговле торговой торговые торговых тортосы точек точками точках точку точная точное травково травмы ' +
      'травянистое традиций традиционная традиционное традиционном традиционным традиционных традицию траз-уж ' +
      'трактовки трактора трамвай трамплина транзитивное трансаэро транслировался трансляция транспортный ' +
      'транспортных трасса трассировки требования требует требуется тревес тредвелл трек треков трем тренера ' +
      'тренеров тренером тренерской трети треть треугольника трехкратная триба трибуны тридцати триест трижды трий ' +
      'трилогии тринидада тритон трое троллейбус тропаревский трофея трудах труде тская тский тта тузлука тульская ' +
      'тунаков тунис туннельного турецкая турецким туризм турин турине туристический туристов туркменский турне ' +
      'турнейзен турского тушению тушения тхэквондо тщательно тыва тый тыл тысячу тышкевич тэц тюнгюлю тюркских ' +
      'тягач тяжело тяжелоатлетка тяжелым тяжелых тяжесть уари убеждений убеждения уби убийств убийство убиты убитых ' +
      'уважения увеличения увеличилось увеличить увидеть уволен уганды угла угличском угля угол уголовного угрозой ' +
      'угрозы удавалось удается удаления удалился удар ударный удержания удобно удостоена удостоилась уезды уехал ' +
      'узбекистан узбекская узкой узком узлами узнаваемы уид уилсон уильямс уир указано указывает укладка укра ' +
      'украинских украину украинцы укрепление уладз улейминского улицами улицей улицу уличных улусе улучшения улы ' +
      'ульяновской ума умеренных умершего умерших умирает умм универсиады университетом уникальный уничтожена ' +
      'уничтожения уничтожено унр уоррен уоско упаковка упал упинское упоминает упоминания упоминаются употребление ' +
      'употребления употребляемый употребляется управляемых управлял управляющей упраздненной упразднено ура урана ' +
      'уровней уровню урожд урожденной урожденный уроженец уроки уролофов урочища уругвай уругвая усадьбе усиления ' +
      'ускорения условие условиям услугами успехов успехом успешной успешных устав устанавливает устанавливается ' +
      'устанавливающий установил установили установление установления установлено устаревшее устианович устойчиво ' +
      'устойчивого устойчивой устойчивости устойчивые устройствами уступила утверждал утверждают утверждена ' +
      'утверждению утверждения утверждено утида уфа уфе ухналев учалы участвовать участвуют участвующих участка ' +
      'участникам участниками участником учебные учебный учение учеником учения ученого ученым учеными училась ' +
      'училища учредительного учрежден учреждена учреждения учреждениями учрежденная учрежденной учрежденный ушел ' +
      'ушу уэллс уэльс фабио фаза фазу файлами факел факта фактов факторами факторизации фамилиями фантастике ' +
      'фантастической фар фаэнца фаэнце федеральная федеральное федеральном федеральные федеральный федеральным ' +
      'федеральных федерацией федоровка фенербахче феодосий феодосия фердинанд фердинанда фермент ферментов ' +
      'фернандес ферреол фестивалей фехтовальщик фигурирует физик-ядерщик физике физиолог физиологии физиологически ' +
      'физический физического фил филадельфия филиппинский филиппины филолог филологии философа философских ' +
      'философского филофей фильмам фильмами финалист финальную финальных финансирование финансовая финансового ' +
      'финансовый финли финляндия финляндского финно-угорских финском финта фирма фитиля флага флагом флеран флоре ' +
      'флорентийской флоренция флоры флоте флотом фоджа фольклора фонда фондов фондом фонтан форд форда фордзон ' +
      'формат форматах формированию формирует формулировке формулу форт фортепианной фосса фосфата фотоаппарат ' +
      'фотографий фотография фра фрагмент фразу фразы фракции франко франкония францем францией французские ' +
      'французским французское франш-конте франшизы фрегатов фрегаты фреда фредерик фредерика фредрикссон фрейда ' +
      'фрейлина фресками фридрихом фриз фролова фрэнк фукс фукуока фуллер функторы функциональности функция фунтов ' +
      'фуори-ле футболе футболисты футбольная футбольным футзалу футуна фэнтези хаббард хавпачев хавьер хадисов хала ' +
      'халеб халифа хамбер ханкен ханс хансен хантили ханты-мансийского характеризует характеристик характеристики ' +
      'характеристикой характерный характерными харви харли харра-архаб хартфорд харьков харьковская хатиодзи ' +
      'хатчинсона хвойных хебранг хелен херсон хикава хиль-роблес химическая химический химического химической хин ' +
      'хирадо хирург хит-парад хитов хитом хищных хмельная хождение хозяйство хозяйством хоккайдо хоккей хоккейный ' +
      'хокурику холдинг холдинговая холл холма холме холмском хор хорватской хорваты хореограф хорниголд хоровой ' +
      'хором хорхе хоуик хохлома храбрость храме храмов храмом хранение хранятся хребет хребтом христиан ' +
      'христиан-баптистов христианин христианская христианский христианского христианской христианства христианство ' +
      'христо хроника хронологии худия художественного художественную художниками художники художником художницы ' +
      'худших хузестан хуля хунты хуон хью хэйлунцзян цап царей царем цвете цветков цветковых цветной цветок ' +
      'цветопроба целей целиком целое целые целый целых ценгер ценность ценных централ-сити центрально-черноземной ' +
      'центральным центральных центры цепи церквей церковных цеха цзэдуна цзянсу цивилизации цикл цилиндровый цимсен ' +
      'цифровой цифровых цифры цкий цорци цыганского цюрих чайковского чан чанах чангу чарт чартах часовню ' +
      'частная частной частные частный частных частота частотой частях чатучак чаупхрая чейни человек-паук ' +
      'человек-факел человеку человеческой чемпионами чемпионату чемпионкой чемпионский чемпионство чемпионы черепа ' +
      'черепов череповецком череповца черкасова черни чернигов черниговская черно-белый черновицкого черновицкой ' +
      'черное черноморского черные черте черту черты черчение черячукин четверо четверок четвертая четвертом ' +
      'четвертым четвертьфинала четвертьфинале четырехкратная чехия чехословацкого чечено-ингушская чешская чжу чин ' +
      'чиновник чинчай численности численностью числится числом числу чистки чистое чистый читателей чифс члена чная ' +
      'чокхор чрезвычайно чрезвычайным чтения чуваши чувашский чувашской чувств чудовище шабалинском шадеган шали ' +
      'шалон-ан шампани шансонье шанхае шанхай шанхая шаньси шар шарлевиль-мезьера шарлотты шарль шато-гайар ' +
      'шатт-эль шахиди шахматам шахматистка шахматная шахматный шахматных шахрестана шахта шахтер шахты шашкам шашки ' +
      'шведским шведской шведском швейцарского швейцарской шеве шевченко шее шейбанидов шерил шестая шестом шехмань ' +
      'шива шивы шин шириной широкая широкие широкий широким широких широкую широты шкала шкале школьников ' +
      'шлезвиг-гольштейн шлем шнаус шорт-треку шоссейная шоссейной шостак шотландия шотт шри-ланка штаб ' +
      'штаб-квартирой штаты штимле штрпце штутгарт шумба шумерских шумилов шура шушпанка щего щит щупалец щуров ' +
      'эбуций эва эвакуации эвелин эвкалипт эводий эводия эволюции эгейского эд-дивания эдварда эдвин эдгара эдди ' +
      'эдды эдинбургский эдуарда эйнштейна эквадора экзопланет экзопланета экзопланеты эки экологической экономика ' +
      'экономике экономику экономическая экономические экономический экрана экскоммуникация экскурсионный экспедицию ' +
      'эксперимент эксперимента экспериментальный эксплуатации экспозиции экспозиция экстаз электростанция ' +
      'элементарных элементом эль эмануэль эмбриона эми эмилио эмилия-романья эмиль эмих эмиха эмми эмулятор эна ' +
      'эндемик эндометрия эндосперм эндр энергию энергия энн энтомолог энциклопедического эоцен эоцена эпизода ' +
      'эпизоде эпиктет эпоха эрастов эрдекан эрика эритроциты эрнест эро эррера эскудилья эсперантист эссе эссельбах ' +
      'эстафеты эсте эстер эстрады эстуарий этажей этимологии этническая этнический этнических этнограф этнографии ' +
      'эфир эффект эффективность эффекты эх эялет юань юго-восточная юго-восточнее юго-восточном юго-запада югова ' +
      'югославия югославский южно-африканской южнокорейская юлианском юлия юнайтед юнг юникой юниорских юниорском ' +
      'юношей юра юридического юридическое юридическую юрием юрисдикции юриспруденции юрма юрьевича явилась явился ' +
      'явление явления являлось являться являющейся являющийся являясь явно ядер ядерного ядра ядре языками яйцо ' +
      'яков ямало-ненецкого ямское янг янка янов янтарное японским японское японском японцев яркая ярких ярко ' +
      'яркости яросла ярославль ярославский ярославского ярославском ярость ястребинка ястребиных яхтсмен '),
    (Cost: 68; Words:
      'абая абдул-азиза абдулинском абдулла абова аборигенов абсолютная абстрактного автоматический автомобильная ' +
      'автомобилями авторство агнесса адамович адаптированный аделаиды адриатическом азовского азовсталь азотного ' +
      'азотной акира аккермане аккумулятор аккумулятора актах актюбинской алания александровском александру ' +
      'алексеевича алессандри алессандро алжире алматы алтаре альбе альбому альбрехт аляксандр американскому ' +
      'аналогичен аналогично аналогичной анархистами анафазы англичан англичанами англию ангус ангуса андеграунда ' +
      'андреевского андреевское аниме-фильм анонса анонсировала анонсированы ансамблей антигоном антиквар ' +
      'антрепренер антрополог антропологический антуан антуана аой аполло аппаратных аптеки апулия ар-деко арабском ' +
      'арату аргос аргуново аренду аризоне аристиппа аркадьевич армавир арман архибазилике архивной асафьева асень ' +
      'асламбек аспекте ассортимент ассоциируется астероидов асти астра астронавт астрономического астрономической ' +
      'атлантики атлантический атомы аттестации аура аутфилдер афар афинской афиняне ахматовой бабаевском бабушка ' +
      'баграт баденской базиликата базовым бакалавр балете балтийской балтимор бангкок банкротства бар бария барро ' +
      'барыш барьерного бассейнах башкирской бегуны бездействие бейонсе бела белева белене белки белым бер берген ' +
      'бергман бережанский берендеево бержерак берлинские берн бернард берында бесплатно беспощадно беспроводных ' +
      'бета бибикова биль-бьен биографии бию благове бластулы ближайшее близка близки блино блоггер блум ' +
      'бобони-орсини бобслее богата богатейших богатое богатства богатые богдан богиня богословов богослужения ' +
      'бодричи боекомплект боксеров большевикам большего большими бомбардировочный бороздки бороться боснийская ' +
      'бочаров боярина боятся бразильского бразильской брассом братства братство браунингом брахма бремен бри бриги ' +
      'бригитта бродвейской брюшной буа будапеште буинском булава булгаков буллой бульвар бульон бумага бумаги ' +
      'бурбонов буржуа бурого бутане бухары бушар буюк бывшие быстрого быстрое быховского бэтмен бюргеров вагоны ' +
      'вади-фера важнейшим важное вакуумные валерио валона вальтера варах варшавском василе ватерполист ввода-вывода ' +
      'вдовой вегетации ведомство ведущие везуль веком великобританию велокроссу венецианским венецианском ' +
      'вентральной вентури вергиз веревка вернулась вернулись верные верфь верх верхневолжского верховному вершину ' +
      'веселое веселоярск вестфалия ветров вец вещами взаимное взрывов взят видеоклипы византийским византия вилли ' +
      'вильгельму виндзор вини виноградовском виолончелист вирусным вице-чемпион вича виши включали включения ' +
      'включили влаги владеет владеют владимировка влб вместимость внедрению внесена внесено внешнеполитических ' +
      'внука водяного военно-морские военно-морских военнослужащие возведено возвращены возглавить воздух ' +
      'воздушно-десантных возможностями возрождению воинами воинские воинских войсках вокабул вокальные вокальный ' +
      'вокуев вооружена воплощении вопль воркута воспитывалась восставших восстанавливался восстановить ' +
      'восточногерманская восточным вотье врагами врачей врачи временные всеобщей вспышки встреч всюр всякий входной ' +
      'вхождения выбора выдал выдающимся выделяется вызвана вызванная вызывали выйдет вымирания вымышленном ' +
      'выпускающийся выпустив выпущенным выпущенных выработки выражен выражена выраженные высказал выступающего ' +
      'высшие вытянуто выходившая вышедшие выявили выяснено вьетнамском вячеслав гаага гавран газ газов галактиками ' +
      'галер галилея галицко-волынского галльской гамлета гарднер гарин гастроли гвардейский гебу гебы гектара ' +
      'гектокотиль гельва гемоглобин генерал-лейтенанта генералов генералу генна геном географа географические ' +
      'географического геологический герма геродот гершель геснериевые гетмана гибрид гибридных гигиенист гижиги ' +
      'гитаристом гиюра глазах гласными гликогеноз глубокая глубоко глэдис говоры голобрад гонконга гонконгцев ' +
      'гонорием гончарова гонщика гордость гори горизонт горизонтальной горно-обогатительного города-крепости ' +
      'городов-государств гороховатки горского горьковская горячие госпитале господства государя готовит ' +
      'гравиметрические градостроитель грамматик гребень гребец-байдарочник грег греки грековых гренландии гречи ' +
      'гречишные грибами гринь гриня грицай грозным громовержца груза групповой грязный губой гуманитарного густава ' +
      'густо гынына-кынэ гэльск давыдович дагестанского далейн дальнем дамба дарвин датской движущихся дворцов ' +
      'дворцовый дворянка двукратной дебютировала девятого дед дедовичском действии действительное действовали делай ' +
      'делало делегирование делла делрей-бич дельбрюка демина демоны денвер дени деникина депортированы дереве ' +
      'деревенский деревней деревням деревьях деревянную дерьячейе-немек десятиборье деулин джазовой джана джека ' +
      'джин джина джоди джокер джонсон джордан дзедзи дзержинск дзержонювский диалетеизм диаметра диббук дизайне ' +
      'диморфизм динамических динозавром диониса дионисия дипло директории дирижером дирижировал диску диссертацией ' +
      'дистальной дистрибуцией дистрибуции дия длилось длинноусых длительного длительность длительный дневная дный ' +
      'добавлена добрушского догово додеканес дойбаны доказана доказательств доктором документальная документальной ' +
      'долготы долинах домашним домашняя доменико донецкий досл досрочных достигал доступны драганешты драмы дре ' +
      'древнеримский древнеримской древнерусской древним дронов дружественная дубляжа дункан дурной духовенства ' +
      'духом души дхармасутры дцатый дядей евле еврейским еврейскому еврейству еврея евролиги евросоюза евсеев ' +
      'египет египтом едва еди единичная единокровный единственные ежегодные ежемесячник еженедельная еженедельно ' +
      'епископу ереси ермолинское ермолинскому жакмона жан-бати жанрист жанэ жаргоне желании желающих жене женщине ' +
      'женщину жермен жертвы жесткий живописец-пейзажист живым жидкий жилье жильные жителя жителям жоан жудеце ' +
      'жумагулов журналах забайкальский заболоченном завершила завершилась зависимость заводы завоевание загадочных ' +
      'загробного зайцев закаленного закончилось закрылся закрыты закупки залпового заменены замену занимающий ' +
      'западные записанных запланирована заполненные запорожская запускаемых зарки заросли заслужил заур захватив ' +
      'захватили захватить захвачено защищая зейме зеленой землей земляные земному зимнего злаки злоба злой ' +
      'знаменитыми значимость значимым зодчества зрелищности зрительных зтз зубцовском ивановский ивановского ' +
      'ивановское играющая игроку идентичность идеологического избрано известия изготовление изготовлению издавать ' +
      'издавна издал изданию изменены изменится измеренным измеряется изображающая изогнутый изоляция изотопов ' +
      'израиле изяславича икона иллирийцы ильинецкий именовался именуемое императрица ингредиенты индейцы ' +
      'индивидуальные индустриальный инженерные инженеры инка инков инна инопланетной институтах инструментах ' +
      'инструменты интегрированных иных иов ирландским ирландских иса ископаемые ислама испанские испанским исполнял ' +
      'исполняют используемое использующих испытание исследовательского исследовательскую истощения истребительного ' +
      'исфахан иудеев иэн йан йка йозефа кабелей кавайису кавалеров кавказского кадлубовский кадрового казаки ' +
      'казантип казенная кази казино казначейша казнены казыма каирском кайши какие-либо кал кали калибра калхун ' +
      'камден каменской каменском кампанию кампобассо канберра кандия канзас капоэйре караван-сарай карагайского ' +
      'карамышево кардинала карело-финской карловых картинки касающихся кастилья категориями католического кафе ' +
      'кахнович квадратичным квебекская квентина квинн кей кейт кембридж кемского керри керстена киданей киеве ' +
      'килдэр кильмезском киноактеров киноискусства кинокомпания кинокритиков кинсон киприаном кириллович кировский ' +
      'киселев китаем китайцев китайцы кишечника клавдиев кладбищем кларк классика классифицируются климатом ' +
      'клинтона клитемнестра ключевский книжной кня княжеского князю коалицией ковава ковалевского коваля ковровском ' +
      'кодирования кожууне коимбра колин коллегией коллективные коллекционеров колонистов колонна комаричском ' +
      'комбайн комбинации комиссаров комиссий комментариев коммерческие коммерческий коммуникатор коммунистического ' +
      'коммутаторы комнате компетенции комплектованием композитором конате конголезский конкуренции конкурсной ' +
      'конницей конного конный консеквенциализма конституцией консультативный контактах континент континента контора ' +
      'конфликту концентрационные концепций концепцию кончики конъ кооператива кооперативом координат координации ' +
      'копеечник кораблями кормянском корректируется корюковском космодрома костные костромская костюмам кото кошек ' +
      'кошкарколь краковский красавчик красивой красноармейск краями кредит кременчугский кремля крестом крестьянина ' +
      'крешимир кристаллизации кристаллическое кристаллограф кричев кровавая кроу-лагун крупнее крупнейшими крупном ' +
      'крупноформатные крылатское крыш крюгер кубинских кудашев кузя культурная культурные кумык кумыкского купанг ' +
      'купца купцов куриен курок курск курфюрста курфюршеский куско кушелка кэрол лаврентьевской ладыженского лажеду ' +
      'лазерной лайона ламо ландфогтом лапидариев лапидарий ласло латеранской латыни лва левин легендам легендариуме ' +
      'легкими ледостав леды ледяной лекарственных лене лео леовском леонов леонтий лестница лестничном летчиком ' +
      'лжедмитрия либавы либеральной лидерство лиза лилия лимбург лирики листинг литературоведа литой лицей ' +
      'лицензией лицензия личного личной личный лли ллоп лодева лозанна локрийцев лоо лопастейка лордов лотоса лсон ' +
      'лузитания луизиана луизой лунной лутон луций лысковском льев льеж лька любви любовного людовике ' +
      'люксембургский лютера лютером лютиковые магаданской магне мадагаскар мадридского майсен майского македонской ' +
      'макинтайр маккей макки макросемье максимума мальчика манстер мантия мануфактуры манфред марафона мариано ' +
      'марингарр марино мариуполе маркетинга маршрута маршрутов маршруты мас масаеси масатекский масонства ' +
      'мастерства масштаб масштабе математических мати мгимо мегапарсек международному междуреченск мембраны ' +
      'меньшинство мессы механические меча меченосцев мечом мечты мещанский микко милане милета мили миллиметра ' +
      'министерстве минский мирмека миррен миссий миссионерской митинге мифических мифологический мифология михайл ' +
      'михал михалкова мичурино млб многолетнего многолетнюю многопартийные могущества могущественный модулей моей ' +
      'мозаики мойле мок молдаван молекулярной молизе молитва молочным молочными монастырская монашествующих ' +
      'монморанси монреаль мор моральную мордой мореплаватель мороженого мортагуа москвы-реки мостов мостом мотив ' +
      'мотострелковая моцарта мрачность мстиславский муезерского мурад мусульманами мэриленд наблюдать наблюдениям ' +
      'наволок нагорья награждение нагрузку надевается надзору надписей названные назир назначался называемого ' +
      'наибольшего наибольшие наивысшая наилегчайшем наименований наличия налоговой намибии написанной написать ' +
      'напитка напитки напоминающая направленная народность нарцисса населенным насилию насильственного настольному ' +
      'наступавших наступлением нат наука наумовка находившаяся нации национализм национальностью начальном ' +
      'начальством нашвилл нди ндо небольшую невада невера неврологии недостатки незначительно неизвестен ' +
      'неизвестный некоммерческий некрасова некрасовском необходим необходима необходимых необычный неоднозначные ' +
      'непецино непризнанной непристойности нервной неславянского нестабильности несущие несчастья неудачной нефть ' +
      'нижнетуринского николаса никольском нило-сахарской нилоты нильс ноа новатор новгород-северском новинка ' +
      'номинация норвежская нормальная нормированию носителей носителях нур нынешнего оахака ' +
      'обвинений обеспечивающие обитаемый обитающий обладателю обладающий областной облачения обложке оборонной ' +
      'оборудование образовались образу образуя образцам образцами обратился обращается обращались обрел обрядов ' +
      'обстоятельствами обширные общаге общественно-политической общность общую объединением объективно объявило ' +
      'объясняют обязывался овация оверни овернь оводов овощей овчинникова ограниченно ограниченное ограниченными ' +
      'одесская оджибве одиннадцати одиннадцатый одними одноглазым одноэлектронного озвучили ойконим окада окадзаки ' +
      'оказывать оказываются окаменелостей оканчивается океан океания окончила окрас окраске окрестных окружного ' +
      'оксера окситания октябрьском олавиде олди олександр оленях олизара олимп олимпийские олимпийскими онимов ' +
      'опасным описана описываемых оппозиционер опр оправдание определенными определено определяют определяются ' +
      'определяющих оптическая опунтского организаторами организаторы организованных оре орехами орлеан орлеанский ' +
      'орнитолог орнитолога орша освободить освобождается освоении осиновка осипович осматривали основа основанному ' +
      'основанные оставивших оставил остался остатком остер островского осуществляют ответа ответственность ' +
      'отвечающего отказалась отклонение откровенным открывают открылась открытии отличить отличный отличным ' +
      'отмечена отнесена относительная отомстить отпечатки отправилась отрицает отстраненная отходят отцовской ' +
      'офисных официальная ошибкой па-де паб павильоны павловский падает паканди пакистанский палестинской пальмира ' +
      'памвы панама панталиха паоло пап папской паразиты параллельных парана парламентской парной парный пародией ' +
      'парус парусный паскаль патриот патрицианского пгниу певцом пегий пен-клуба пенсионных первоначальные ' +
      'перебралась перебрался переведено переведены перевел переводили переводов переворот перегинской перегоне ' +
      'передав переживает переименовано перекрестке перемешаны перемещение перемещениями переносить переносном ' +
      'переславля-залесского перестал перестала перестают переходили перечень периодах периодической периферии ' +
      'периферийной перкунаса персидской персональные пертский песням песнях песчаные песчаных петропавловском ' +
      'печатной пикассо пикуля пикфорд пилота пилотируемые пименом пингвин пинелли пионерской питается питательных ' +
      'питают питьевой пишущих пия плавники планетарный пластичность платили платиновую плевенской племянники ' +
      'племяннику плодовых плодотворную площадке площадки победительницей победой поведении повелел повлияли ' +
      'повседневной погара погодных подвид подготовку подготовлен поддерживал поделена подляшские поднимался ' +
      'поднимаются подножия подписана подразделяются подтвердил подчинялась пожаловано пожвы позволит поздние ' +
      'позиций показано показатели покончив покончил покрытие покупателей полабских полевичка полеводческой полеты ' +
      'полибий политиком политически полицейские полицейскими полнометражным полнометражных половодье половой ' +
      'положительный полтавский полураспада полушарии пользовании пользовательский пользоваться полюсу поместье ' +
      'помещен помещений помогать пониженной понтиака понхва попадают популяризатор популяцию попытку поровну ' +
      'порту-алегри портфелем порты порфирио посвящено поселенцами поселковый посетителей посещаемости посещали ' +
      'посла послание послевоенной последовавшего последующей посольстве посреди поступила потенца потерянный ' +
      'похоронены почетное почтовое поэм поэту появлении правдоподобную править правовых прагматизм практикой ' +
      'практику превзошел предварительная предварительного предводитель предком предлагают предлагая предложением ' +
      'предоставили предоставить предоставлена предоставлялись предписаниями предположении предположения ' +
      'предпринятая представителям представленная представлявших предстоит прежней прекращена премпенсуа премьеру ' +
      'преобладанием преображенской преобразовывается преподавания преподает препятствовать прескотт преследованиями ' +
      'преступление преступник претория прибегал приближения приведенные привлекает приглашен приговор приграничном ' +
      'придворный приема приза признака признаком признательности призовой прилузском применяемого примеру ' +
      'принадлежала принесла принимавшая принятый приобретают приобретен приобретена присоединились приставка приход ' +
      'приходов причисляют проблемами провинциальных проводили проводимого проводимым провокации программный ' +
      'прогрессивное продавец продают продвижение продюсеров продюсером проектное проектных прозвучала производился ' +
      'производит производительность производная происшествие проконсулы прологом проложена промежуток промыслу ' +
      'промышленника промышленные проповедник пропреторы пропустив проспекте просты просьбой протекающая противником ' +
      'протоиерей протоку протомицес профессиональная профессиональное проханов проханова проходить прочими ' +
      'прошлогодние прошу прусская прусские прямая прямое психиатрическая птицетазовых публикуются пункте пусть ' +
      'путина пуэрто-риканский пшемыслав пшеницы пыли пятидесятнице пятнадцать пятом работавшая работам ' +
      'работоспособности рабочем рабства равенство раде раджа радикал радиостанции разбирательств развивалась ' +
      'развивался разговаривали разделенных разделу различной размерам разнообразен разнообразных разобраться ' +
      'разошелся разрушаются разрушение разрушению райли ракета ракетный раки ракурс рамешковском раскрашивают ' +
      'располагающийся распространенность рассвете рассказывал расследованию рассматривают рассмотрение рассмотрении ' +
      'расстояниях расстрелом рассчитанные рассчитаны растущих расходятся расцвета расчетами ратхор рафаэ рахаб ' +
      'рацион рашед реа реабилитации реакция реализуется реальность ребенком регулярными реестре реестровых ' +
      'режиссерами режиссура резолюция рейхсфюрера рекордов рекордсменка религиозную религию релизом ремейк ' +
      'ремесленное ремиксов ремиксы ремонтной рен рептилий републици республиканский республиканских рестлинге ' +
      'ресурсами референт речах речной рида римана римлянами римским римских римском рис риски рифа рифов рихарда ' +
      'родились родителя родословную родство рожден рождество розария рой роймиллерит ролей романах романовых ' +
      'романом романтизма росписи росси российскому рось роутеров руанды рудаков рудной рудольфович ' +
      'руками руководителю руководящих рукописи румынские румынскими русановская русскую руфин ручьев рыбаков ' +
      'рыбацкий рыжий рынком рыцарь рэп-группы рюкю рянжин сабах савко сады сайтаме салавате салис самаркандской ' +
      'самарский самец самих самкой самолетами самостоятельность самоуправлений сан-марино сангарская сангворском ' +
      'санкт-петербургская санта санта-анна санья саратова сарказма сасыкколя сатира сатрапии сатурн саурона ' +
      'сафоново сборов сбоя свеннборг свенсена свергнут свергнутого сверхновая светла светового свинец свиты свифт ' +
      'свойственная связанной связям святополка священники священные священный сделанные сделанных севастополь ' +
      'севастополя северо-западное северокорейский седергрен седловина седрик сезар сезонах сезону секретной секторе ' +
      'сектором секунды селищна селлу сельскую сельта семейный семейству семиборье семидесяти сент-айвс ' +
      'сент-женевьев сент-мора сентябрь-октябрь сентябрьской сепарин сепсис середина серрано сертификат ' +
      'сертифицирован серыми сетевых сетью сибирского сигнальщик сигурда сигурде сидония сиена сикст сикста силой ' +
      'силосоуборочный сильной символьном симиренко сингапура синий синтезатора синьцзян-уйгурского систематике ' +
      'ситуациям сихотэ-алиня сия сказка скандалом скетч-шоу складки скрещивании слабый славист славное славянские ' +
      'сладкие следующими следы слободзейского слободо-туринском слоем сложностью слом службами служения случается ' +
      'слэшер смертности смесь смесью смешанное смещения смогла смолвиля смольном снизить собаки собирает собрала ' +
      'собран собранные совата советскому совладелец совместных соединен соединены сожжения созданном сокс солей ' +
      'соленое солера солидарность солнечных солнцем соловьева соломоновых солт-лейк сомерсете сообщением сообщить ' +
      'сооружением соосновательница соответствующим сопротивлялись соратников сороки сослан составляющее ' +
      'состоявшееся состязания соучредитель сохранению сохранил сохранила сохраняет соцветий социальное социальном ' +
      'социальными сочетании сошниковского союзов спаркс спасского спб спектроскопии специализированные ' +
      'специфические спецэффектов спикером списком споров способного способностями способные способствовало ' +
      'способствовать способы справедливость справочник спродюсирована спутником спящей сражались срастаются ' +
      'средневековом српско стабилизации ставит ставшее стампа стандартного стандартной станице становление ' +
      'старейшин старика стародубского старр стека стековые стендап-комик стереотип стили стихах стихов столетий ' +
      'столицу столичной стофер стран-участниц стран-членов страницы стратега стрелка стремление стриминговом стров ' +
      'строевой строивший структур структурный студенческого студия студиями суак субботам субкомпактный субрегиона ' +
      'суверенных судебных судейства судоверфского судоходна суммарное сумму сумон суперзлодей супермен суре ' +
      'сурового сухие сухожилия существовавший суэ сформировал сформировалась сформулировал схемы схожесть считали ' +
      'съежи сырья сьюзан сюжету тавильдара таджикистан тай тайвань тайваня тайдун тайна тайтенс тайханшань таксоны ' +
      'тал таланов таллин танака тане танзании танцы тарковских тарногского тарском татарстане твердое твердых ' +
      'театром телепередач темному темпеста теориями терактов терещенская термоядерной терская теруэль техасская ' +
      'тибетских тиверцы тигильский тиерп тимофеев тимофея тиражом тироля титикака ткач толидо толкина ' +
      'толкований толстокожий тольятти тона тонкая тонкие торгового травм традицией трансильвании транскрипция ' +
      'трансформации треках тренировался третьи тринадцатого тринидад тринидаде троксерутина трон тропа трофей ' +
      'трубопроводов трудится трудностей тугузов тупик турбина туристического турки турку тусклая тутаевском тушиных ' +
      'тывы тылу тьюпело тюкавин тяглых тяжелыми убийцу увала уватском увлекался углеуральский углубление угодья ' +
      'удалена удаление удары удерживается удобства удомля удостоился уездно-губернского уездов узбекского узкие ' +
      'узкий узлом узнать уйг указывается украинцев украшение укреплением уличи умершие умственными университетах ' +
      'унии унифицированный уничтожать уничтожить уолтон уошито употребляют уппсала ургакш уровнями урука успенский ' +
      'успешная успешную уссурка устанавливают установки устройствам устройству утверждали утверждение утеряны ' +
      'уходил учебника ученой ученый-математик ученый-медик ученый-химик ученых-астрономов учета учителя учредить ' +
      'учтены уэльса фабрики файлов фактом факторов фамилию фанатов фантаста фарерский фатьмы федерико федоровское ' +
      'фелипе феминистка фемтосекундная ферлингетти ферна фзу фигурант физик-теоретик физика филиалы филиппом ' +
      'филиппу философия философов финального финансовые фирменных флорентийского флориде фокс фольклорист фомич ' +
      'форвард форест формулировку форпост форсунки фосфатазы фотоаппарата фотоаппараты фотопленка фотопленки франка ' +
      'франси франца фрегат фриланд фристайлистка футуна-анива фэй хаббарда хаббл хакасии характеризуют ' +
      'характеру харлем хата хатки хеви-метал хельмесбергера херши хиираги хичкока хлебороб хмельницком ' +
      'ховка хога ходить хоккейная хоккея холина холодные холодным хормейстер хортона хоть храмах храмы хребтов ' +
      'христова хронике художник-портретист хухтала хфс хэбэй царевич царского царьграде цветка цветные цветовой цен ' +
      'ценные центральное центрах церковного церковнославянско-западнорусский церматт цивилизация цинциннати ' +
      'циркония цифр цицикар чада чарли частное чего-либо человека-факела челюсти челябинска чемодана чемоданов ' +
      'чемпионаты чемпионские чепка черемисиновском череха чертами четвертую чечен чжурчжэни чжэн чиновников ' +
      'чисто чите чичен-ица чувства шадринском шайб шарженьга шару шатору шахте шведскую швейцарию шебекинского ' +
      'шебекинском шевченковском шей шекспир шемьи-заде шилько шкловского школах школой шоссейного шоссейных ' +
      'шостка шпейергау шпонгейма штатом шторм шукюров шумеров шуток шхербота щигровского эволюционизм эволюцию ' +
      'эдвардс эквадор эквивалентно эквивалентности эквивалентность экипажей экономическими экономическом ' +
      'экс-рекордсмен эксетер эксплуатируется экспонаты электронами электронная электронов электротехническая ' +
      'электрофизических элладской эллис эльяхин эмансипации эмерит-профессор эмигрантов эмигрировал эмпирическим ' +
      'эрне эрп эсперанто эстафетах эстрадный этельреда эфиопского эффекта эффективнее эффектом эхо эшмола ' +
      'эштремадура юбилею юбилея юго-западного южному юкатан юмора юначки юности юты являющимся ягнят ягодами ягуара ' +
      'ядерной языкам язычестве якобы ямпольский ямщики янса янсы японскими ярким яркость яссах яцек ')
  );

var
  GEnglishWords: TDictionary<string, Integer>;
  GRussianWords: TDictionary<string, Integer>;
  GEnglishSorted: TArray<string>;
  GRussianSorted: TArray<string>;

function LoadTiers(const ATiers: array of TWordTier): TDictionary<string, Integer>;
var
  Tier: TWordTier;
  S, Word: string;
  Len, I, StartIdx: Integer;
begin
  Result := TDictionary<string, Integer>.Create(16384);
  for Tier in ATiers do
  begin
    S := Tier.Words;
    Len := Length(S);
    I := 1;
    while I <= Len do
    begin
      while (I <= Len) and (S[I] = ' ') do
        Inc(I);
      StartIdx := I;
      while (I <= Len) and (S[I] <> ' ') do
        Inc(I);
      if I > StartIdx then
      begin
        SetString(Word, PChar(@S[StartIdx]), I - StartIdx);
        Result.AddOrSetValue(Word, Tier.Cost);
      end;
    end;
  end;
end;

function WordCost(const ALower: string; ALang: TLangKind): Integer;
begin
  case ALang of
    lkEN:
      if not GEnglishWords.TryGetValue(ALower, Result) then
        Result := -1;
    lkRU:
      if not GRussianWords.TryGetValue(FoldYo(ALower), Result) then
        Result := -1;
  else
    Result := -1;
  end;
end;

function SortedWords(ADict: TDictionary<string, Integer>): TArray<string>;
begin
  Result := ADict.Keys.ToArray;
  TArray.Sort<string>(Result, TStringComparer.Ordinal);
end;

{ The words are sorted, so those that begin with APrefix are contiguous and
  start at the first word not below it. }
function SortedHasPrefix(const AWords: TArray<string>;
  const APrefix: string): Boolean;
var
  Low, High, Mid: Integer;
begin
  if APrefix = '' then
    Exit(False);
  Low := 0;
  High := Length(AWords);
  while Low < High do
  begin
    Mid := (Low + High) div 2;
    if CompareStr(AWords[Mid], APrefix) < 0 then
      Low := Mid + 1
    else
      High := Mid;
  end;
  Result := (Low < Length(AWords)) and AWords[Low].StartsWith(APrefix);
end;

function HasWordWithPrefix(const ALower: string; ALang: TLangKind): Boolean;
begin
  case ALang of
    lkEN: Result := SortedHasPrefix(GEnglishSorted, ALower);
    lkRU: Result := SortedHasPrefix(GRussianSorted, FoldYo(ALower));
  else
    Result := False;
  end;
end;

initialization
  GEnglishWords := LoadTiers(EnglishTiers);
  GRussianWords := LoadTiers(RussianTiers);
  GEnglishSorted := SortedWords(GEnglishWords);
  GRussianSorted := SortedWords(GRussianWords);

finalization
  GEnglishWords.Free;
  GRussianWords.Free;

end.
