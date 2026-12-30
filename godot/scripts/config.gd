## Static game data: airports, airlines, routes (ported from the browser game) and the chosen session settings.
class_name Cfg
extends RefCounted

## settings chosen in the main menu (kept across scene reloads)
static var airport := "MUC"
static var position := "tower"       # tower | ground | both | center | all
static var net_room := ""             # multiplayer room code ("" = single player)
static var net_host := false
static var net_name := "Controller"
static var broker := ""               # override, e.g. ws://localhost:9001
static var traffic := 1              # 0 light, 1 normal, 2 busy
static var started := false

const AIRPORTS := {
	"MUC": {arp = "N48 21.2 E011 47.2", ent = "ROKIL N48 31.2 E011 17.0;LANDU N48 35.8 E012 16.4;BETOS N48 06.6 E011 20.5;TILGO N48 07.2 E011 28.0;NAPSA N48 11.2 E012 20.3", ex = "ANKER N48 27.1 E011 37.6;EGG N48 23.8 E012 45.0;GIVMI N48 42.1 E011 21.9;KPT N47 44.7 E010 21.0;KIRDI N48 12.5 E012 49.3;MIQ N48 34.2 E011 35.9;NEGRA N47 43.3 E009 25.6;OBAXA N48 00.7 E011 39.9;RIDAR N48 35.3 E010 48.2;SBG N48 00.2 E012 53.6;TULSI N47 42.1 E011 47.3;UNKEN N47 41.4 E012 41.8;TURBU N47 43.7 E012 07.1",
		icao = "EDDM", name = "Munich", file = "res://data/muc.json", lat = 48.354, lon = 11.786, utc = 1,
		arr = ["26R"], dep = ["26L"], tower = Vector2(-53, -38), eye = 71.0, hills = "alps",
		routes = "LHR:BAW,LHR:DLH,FRA:DLH,JFK:DLH,EWR:UAL,ORD:UAL,YYZ:ACA,DXB:UAE,DOH:QTR,AUH:ETD,SIN:SIA,HKG:CPA,ICN:DLH,PEK:DLH,DEL:DLH,IST:THY,ATH:DLH,FCO:DLH,MAD:IBE,BCN:EWG,LIS:TAP,CDG:AFR,AMS:KLM,ZRH:SWR,VIE:AUA,CPH:SAS,ARN:SAS,HEL:FIN,WAW:LOT,PRG:DLH,BUD:DLH,BER:DLH,HAM:DLH,DUS:EWG,LEJ:BCS,CGN:UPS"},
	"FRA": {arp = "N50 02.0 E008 34.2", ent = "GED N50 24.7 E009 14.9;PSA N49 51.7 E009 20.9;RID N49 46.9 E008 32.5;TAU N50 15.0 E008 09.8", ex = "ANEKI N49 19.0 E008 28.8;AMUGI N50 05.6 E009 46.9;BIBOS N50 45.9 E007 23.2;DKB N49 08.6 E010 14.3;MARUN N50 43.5 E008 37.5;NEKOM N49 20.2 E008 44.0;NOMBO N49 03.8 E010 05.3;RATIM N49 41.6 E009 31.0;ROTEN N49 49.3 E008 01.7;SOBRA N49 51.7 E007 46.5;SULUS N50 04.5 E010 43.7;TOBAK N50 26.7 E008 37.1;ULKIG N49 52.2 E007 43.2",
		icao = "EDDF", name = "Frankfurt", file = "res://data/fra.json", lat = 50.033, lon = 8.570, utc = 1,
		arr = ["25L", "25R"], dep = ["25C"], tower = Vector2(-852, 1330), eye = 66.0, hills = "taunus",
		routes = "JFK:DLH,EWR:UAL,ORD:AAL,LAX:DLH,SFO:UAL,MIA:DLH,YYZ:ACA,DXB:UAE,DOH:QTR,AUH:ETD,SIN:SIA,HKG:CPA,HND:DLH,ICN:DLH,PEK:DLH,DEL:DLH,BOM:DLH,JNB:DLH,CAI:DLH,IST:THY,LHR:BAW,CDG:AFR,AMS:KLM,ZRH:SWR,VIE:AUA,CPH:SAS,MAD:IBE,BCN:DLH,LIS:TAP,ATH:DLH,FCO:DLH,WAW:LOT,PRG:DLH,BUD:DLH,MUC:DLH,BER:DLH,HAM:DLH,ORD:GEC,LUX:CLX"},
	"LHR": {arp = "N51 28.7 W000 27.7", ent = "BIG N51 19.9 E000 02.1;OCK N51 18.3 W000 26.8;LAM N51 38.8 E000 09.1;BNN N51 43.6 W000 33.0", ex = "BPK N51 45.0 W000 06.4;CPT N51 29.5 W001 13.2;DET N51 18.2 E000 35.8;DVR N51 09.8 E001 21.6;MAY N51 01.0 E000 07.0;MID N51 03.2 W000 37.5;SAM N50 57.3 W001 20.7;BUZAD N51 56.5 W000 33.1;WOBUN N52 01.2 W000 44.0",
		icao = "EGLL", name = "London Heathrow", file = "res://data/lhr.json", lat = 51.470, lon = -0.454, utc = 0,
		arr = ["27R"], dep = ["27L"], tower = Vector2(-266, -730), eye = 80.0, hills = "",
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

const ROLES := {"tower": ["T"], "ground": ["G"], "both": ["G", "T"], "center": ["C"], "all": ["G", "T", "C"]}
const ROLE_NAMES := {"tower": "Tower", "ground": "Ground", "both": "Ground + Tower", "center": "Center (radar)", "all": "All positions"}

## "N48 21.2 E011 47.2" -> Vector2(lat, lon)
static func ll(t: String) -> Vector2:
	var p := t.split(" ")
	var la := float(p[0].substr(1, 2)) + float(p[1]) / 60.0
	var lo := float(p[2].substr(1, 3)) + float(p[3]) / 60.0
	return Vector2(-la if p[0].begins_with("S") else la, -lo if p[2].begins_with("W") else lo)

## lat/lon -> local map metres (x east, y north) around the airport reference point
static func to_map(t: String) -> Vector2:
	var o := ll(cfg().arp)
	var q := ll(t)
	return Vector2((q.y - o.y) * cos(deg_to_rad(o.x)) * 111320.0, (q.x - o.x) * 110540.0)

static func fixes(kind: String) -> Dictionary:
	var out := {}
	for e in String(cfg()[kind]).split(";"):
		var i := e.find(" ")
		out[e.substr(0, i)] = to_map(e.substr(i + 1))
	return out
