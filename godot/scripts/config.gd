## Static game data: airports, airlines, routes (ported from the browser game) and the chosen session settings.
class_name Cfg
extends RefCounted

## settings chosen in the main menu (kept across scene reloads)
static var airport := "MUC"
static var position := "tower"       # tower | ground | both
static var traffic := 1              # 0 light, 1 normal, 2 busy
static var started := false

const AIRPORTS := {
	"MUC": {icao = "EDDM", name = "Munich", file = "res://data/muc.json", lat = 48.354, lon = 11.786, utc = 1,
		arr = ["26R"], dep = ["26L"], tower = Vector2(-560, 0), eye = 71.0, hills = "alps",
		routes = "LHR:BAW,LHR:DLH,FRA:DLH,JFK:DLH,EWR:UAL,ORD:UAL,YYZ:ACA,DXB:UAE,DOH:QTR,AUH:ETD,SIN:SIA,HKG:CPA,ICN:DLH,PEK:DLH,DEL:DLH,IST:THY,ATH:DLH,FCO:DLH,MAD:IBE,BCN:EWG,LIS:TAP,CDG:AFR,AMS:KLM,ZRH:SWR,VIE:AUA,CPH:SAS,ARN:SAS,HEL:FIN,WAW:LOT,PRG:DLH,BUD:DLH,BER:DLH,HAM:DLH,DUS:EWG,LEJ:BCS,CGN:UPS"},
	"FRA": {icao = "EDDF", name = "Frankfurt", file = "res://data/fra.json", lat = 50.033, lon = 8.570, utc = 1,
		arr = ["25L", "25R"], dep = ["25C"], tower = Vector2(-709, 1305), eye = 66.0, hills = "taunus",
		routes = "JFK:DLH,EWR:UAL,ORD:AAL,LAX:DLH,SFO:UAL,MIA:DLH,YYZ:ACA,DXB:UAE,DOH:QTR,AUH:ETD,SIN:SIA,HKG:CPA,HND:DLH,ICN:DLH,PEK:DLH,DEL:DLH,BOM:DLH,JNB:DLH,CAI:DLH,IST:THY,LHR:BAW,CDG:AFR,AMS:KLM,ZRH:SWR,VIE:AUA,CPH:SAS,MAD:IBE,BCN:DLH,LIS:TAP,ATH:DLH,FCO:DLH,WAW:LOT,PRG:DLH,BUD:DLH,MUC:DLH,BER:DLH,HAM:DLH,ORD:GEC,LUX:CLX"},
	"LHR": {icao = "EGLL", name = "London Heathrow", file = "res://data/lhr.json", lat = 51.470, lon = -0.454, utc = 0,
		arr = ["27R"], dep = ["27L"], tower = Vector2(98, -830), eye = 84.0, hills = "",
		routes = "JFK:BAW,JFK:VIR,JFK:AAL,JFK:DAL,LAX:BAW,ORD:BAW,SFO:UAL,YYZ:ACA,DXB:UAE,DOH:QTR,AUH:ETD,SIN:SIA,HKG:CPA,HND:BAW,DEL:BAW,BOM:VIR,JNB:BAW,CAI:BAW,IST:THY,EDI:BAW,MAN:BAW,AMS:KLM,CDG:AFR,FRA:DLH,MUC:DLH,ZRH:SWR,VIE:AUA,CPH:SAS,MAD:IBE,BCN:BAW,LIS:TAP,ATH:BAW,FCO:BAW,WAW:LOT,PRG:BAW,BUD:BAW,DUB:BAW"},
}

## code: [telephony, narrow types, wide types, tail colour, livery style]
const AIRLINES := {
	"DLH": ["Lufthansa", "A320,A321", "A359,B748,A346", Color(0.04, 0.10, 0.30), {engine = Color(0.04, 0.10, 0.30)}],
	"BAW": ["Speedbird", "A320,A319", "B77W,A388,B789", Color(0.10, 0.17, 0.42), {belly = 1.0}],
	"VIR": ["Virgin", "A320", "A35K,B789", Color(0.75, 0.05, 0.15), {}],
	"AAL": ["American", "A321", "B772", Color(0.70, 0.72, 0.75), {cheat = 1.0}],
	"UAL": ["United", "B739", "B789", Color(0.05, 0.13, 0.35), {belly = 1.0}],
	"DAL": ["Delta", "A320", "A333", Color(0.05, 0.15, 0.35), {belly = 1.0}],
	"ACA": ["Air Canada", "A320", "B789", Color(0.08, 0.08, 0.09), {}],
	"UAE": ["Emirates", "A320", "A388,B77W", Color(0.80, 0.08, 0.10), {cheat = 1.0}],
	"QTR": ["Qatari", "A320", "A359,B788", Color(0.36, 0.05, 0.20), {}],
	"ETD": ["Etihad", "A320", "B789", Color(0.60, 0.50, 0.30), {}],
	"SIA": ["Singapore", "A320", "A359", Color(0.08, 0.12, 0.35), {cheat = 1.0}],
	"CPA": ["Cathay", "A320", "B77W", Color(0.0, 0.38, 0.35), {}],
	"THY": ["Turkish", "A321", "B77W", Color(0.80, 0.05, 0.08), {}],
	"AFR": ["Air France", "A320", "A359", Color(0.0, 0.15, 0.45), {}],
	"KLM": ["KLM", "E190", "B789", Color(0.0, 0.55, 0.85), {top = 1.0, engine = Color(0.0, 0.55, 0.85)}],
	"SWR": ["Swiss", "A220", "A333", Color(0.83, 0.10, 0.10), {}],
	"AUA": ["Austrian", "E195", "B772", Color(0.78, 0.06, 0.13), {}],
	"EWG": ["Eurowings", "A320", "A333", Color(0.50, 0.07, 0.30), {}],
	"IBE": ["Iberia", "A320", "A333", Color(0.85, 0.15, 0.12), {}],
	"TAP": ["Air Portugal", "A320", "A333", Color(0.0, 0.45, 0.25), {}],
	"SAS": ["Scandinavian", "A320", "A359", Color(0.05, 0.10, 0.35), {}],
	"FIN": ["Finnair", "A320", "A359", Color(0.0, 0.18, 0.50), {}],
	"LOT": ["LOT", "E195", "B789", Color(0.05, 0.15, 0.40), {}],
	"BCS": ["Dahl", "B752", "A306,B763", Color(0.95, 0.80, 0.05), {}],
	"UPS": ["UPS", "B763", "B748,MD11", Color(0.30, 0.20, 0.10), {top = 1.0}],
	"GEC": ["Lufthansa Cargo", "B77F", "B77F", Color(0.04, 0.10, 0.30), {}],
	"CLX": ["Cargolux", "B748", "B748", Color(0.75, 0.10, 0.12), {}],
}

const WIDE := ["A359", "A35K", "A346", "A388", "A333", "A306", "B748", "B77W", "B772", "B789", "B788", "B763", "B77F", "MD11"]

static func cfg() -> Dictionary:
	return AIRPORTS[airport]

## local time offset in hours incl. EU/UK summer time
static func utc_offset() -> int:
	var d := Time.get_datetime_dict_from_system(true)
	var summer: bool = d.month > 3 and d.month < 10 or (d.month == 3 and d.day >= 25) or (d.month == 10 and d.day < 25)
	return cfg().utc + (1 if summer else 0)
