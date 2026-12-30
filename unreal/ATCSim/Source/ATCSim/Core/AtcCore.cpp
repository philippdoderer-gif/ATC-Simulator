#include "AtcCore.h"
#include "Json.h"
#include <algorithm>
#include <cstdarg>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <queue>

namespace atc {

static const double PI_ = 3.14159265358979323846;
static const double GS = 0.0524;          // tan(3 deg)
static const double NM = 1852.0;
static const double KT = 0.5144;

double V2::length() const { return std::sqrt(x * x + y * y); }
double V2::angle() const { return std::atan2(y, x); }
V2 V2::normalized() const { double l = length(); return l > 0 ? V2(x / l, y / l) : V2(); }

// ------------------------------------------------------------------ helpers (Godot semantics)
static double MoveToward(double a, double b, double d) { return std::fabs(b - a) <= d ? b : a + (b > a ? d : -d); }
static double Clamp(double v, double a, double b) { return v < a ? a : (v > b ? b : v); }
static double Fposmod(double a, double b) { double r = std::fmod(a, b); return r < 0 ? r + b : r; }
static double Wrapf(double v, double lo, double hi) { double r = hi - lo; return lo + Fposmod(v - lo, r); }
static double AngleDiff(double from, double to) { return Wrapf(to - from, -PI_, PI_); }
static double LerpAngle(double a, double b, double t) { return a + AngleDiff(a, b) * t; }
static double Deg(double r) { return r * 180.0 / PI_; }
static double Rad(double d) { return d * PI_ / 180.0; }
static double Lerp(double a, double b, double t) { return a + (b - a) * t; }

static std::string Lower(std::string s) { for (auto& c : s) c = (char)std::tolower((unsigned char)c); return s; }
static std::string Upper(std::string s) { for (auto& c : s) c = (char)std::toupper((unsigned char)c); return s; }
static bool Contains(const std::string& s, const std::string& w) { return s.find(w) != std::string::npos; }
static bool StartsWith(const std::string& s, const std::string& p) { return s.compare(0, p.size(), p) == 0; }
static bool EndsWith(const std::string& s, const std::string& p) { return s.size() >= p.size() && s.compare(s.size() - p.size(), p.size(), p) == 0; }
static std::string ReplaceAll(std::string s, const std::string& a, const std::string& b) {
	size_t i = 0;
	while ((i = s.find(a, i)) != std::string::npos) { s.replace(i, a.size(), b); i += b.size(); }
	return s;
}
static std::vector<std::string> Split(const std::string& s, char sep) {
	std::vector<std::string> out; std::string cur;
	for (char c : s) { if (c == sep) { out.push_back(cur); cur.clear(); } else cur += c; }
	out.push_back(cur);
	return out;
}
static std::vector<std::string> Words(const std::string& s) {
	std::vector<std::string> out; std::string cur;
	for (char c : s) { if (c == ' ') { if (!cur.empty()) out.push_back(cur); cur.clear(); } else cur += c; }
	if (!cur.empty()) out.push_back(cur);
	return out;
}
static bool AllDigits(const std::string& s) { if (s.empty()) return false; for (char c : s) if (!std::isdigit((unsigned char)c)) return false; return true; }
static std::string Fmt(const char* f, ...) {
	char buf[512];
	va_list ap; va_start(ap, f); std::vsnprintf(buf, sizeof buf, f, ap); va_end(ap);
	return buf;
}
static std::string Join(const std::vector<std::string>& v, const std::string& sep) {
	std::string o; for (size_t i = 0; i < v.size(); ++i) { if (i) o += sep; o += v[i]; } return o;
}
static unsigned StrHash(const std::string& s) { unsigned h = 2166136261u; for (char c : s) { h ^= (unsigned char)c; h *= 16777619u; } return h; }

// ------------------------------------------------------------------ static data
static const std::vector<AirportInfo> kAirports = {
	{"MUC", "EDDM", "Munich", "muc.json", 48.353331, 11.786665, 495.0, 48.354, 11.786, 1, {"26R"}, {"26L"}, -53, -38, 71.0,
		"N48 21.2 E011 47.2",
		"ROKIL N48 31.2 E011 17.0;LANDU N48 35.8 E012 16.4;BETOS N48 06.6 E011 20.5;TILGO N48 07.2 E011 28.0;NAPSA N48 11.2 E012 20.3",
		"ANKER N48 27.1 E011 37.6;EGG N48 23.8 E012 45.0;GIVMI N48 42.1 E011 21.9;KPT N47 44.7 E010 21.0;KIRDI N48 12.5 E012 49.3;MIQ N48 34.2 E011 35.9;NEGRA N47 43.3 E009 25.6;OBAXA N48 00.7 E011 39.9;RIDAR N48 35.3 E010 48.2;SBG N48 00.2 E012 53.6;TULSI N47 42.1 E011 47.3;UNKEN N47 41.4 E012 41.8;TURBU N47 43.7 E012 07.1",
		"LHR:BAW,LHR:DLH,FRA:DLH,JFK:DLH,EWR:UAL,ORD:UAL,YYZ:ACA,DXB:UAE,DOH:QTR,AUH:ETD,SIN:SIA,HKG:CPA,ICN:DLH,PEK:DLH,DEL:DLH,IST:THY,ATH:DLH,FCO:DLH,MAD:IBE,BCN:EWG,LIS:TAP,CDG:AFR,AMS:KLM,ZRH:SWR,VIE:AUA,CPH:SAS,ARN:SAS,HEL:FIN,WAW:LOT,PRG:DLH,BUD:DLH,BER:DLH,HAM:DLH,DUS:EWG,LEJ:BCS,CGN:UPS"},
	{"FRA", "EDDF", "Frankfurt", "fra.json", 50.033289, 8.569979, 159.0, 50.033, 8.570, 1, {"25L", "25R"}, {"25C"}, -852, 1330, 66.0,
		"N50 02.0 E008 34.2",
		"GED N50 24.7 E009 14.9;PSA N49 51.7 E009 20.9;RID N49 46.9 E008 32.5;TAU N50 15.0 E008 09.8",
		"ANEKI N49 19.0 E008 28.8;AMUGI N50 05.6 E009 46.9;BIBOS N50 45.9 E007 23.2;DKB N49 08.6 E010 14.3;MARUN N50 43.5 E008 37.5;NEKOM N49 20.2 E008 44.0;NOMBO N49 03.8 E010 05.3;RATIM N49 41.6 E009 31.0;ROTEN N49 49.3 E008 01.7;SOBRA N49 51.7 E007 46.5;SULUS N50 04.5 E010 43.7;TOBAK N50 26.7 E008 37.1;ULKIG N49 52.2 E007 43.2",
		"JFK:DLH,EWR:UAL,ORD:AAL,LAX:DLH,SFO:UAL,MIA:DLH,YYZ:ACA,DXB:UAE,DOH:QTR,AUH:ETD,SIN:SIA,HKG:CPA,HND:DLH,ICN:DLH,PEK:DLH,DEL:DLH,BOM:DLH,JNB:DLH,CAI:DLH,IST:THY,LHR:BAW,CDG:AFR,AMS:KLM,ZRH:SWR,VIE:AUA,CPH:SAS,MAD:IBE,BCN:DLH,LIS:TAP,ATH:DLH,FCO:DLH,WAW:LOT,PRG:DLH,BUD:DLH,MUC:DLH,BER:DLH,HAM:DLH,ORD:GEC,LUX:CLX"},
	{"LHR", "EGLL", "London Heathrow", "lhr.json", 51.478375, -0.461665, 71.0, 51.470, -0.454, 0, {"27R"}, {"27L"}, -266, -730, 80.0,
		"N51 28.7 W000 27.7",
		"BIG N51 19.9 E000 02.1;OCK N51 18.3 W000 26.8;LAM N51 38.8 E000 09.1;BNN N51 43.6 W000 33.0",
		"BPK N51 45.0 W000 06.4;CPT N51 29.5 W001 13.2;DET N51 18.2 E000 35.8;DVR N51 09.8 E001 21.6;MAY N51 01.0 E000 07.0;MID N51 03.2 W000 37.5;SAM N50 57.3 W001 20.7;BUZAD N51 56.5 W000 33.1;WOBUN N52 01.2 W000 44.0",
		"JFK:BAW,JFK:VIR,JFK:AAL,JFK:DAL,LAX:BAW,ORD:BAW,SFO:UAL,YYZ:ACA,DXB:UAE,DOH:QTR,AUH:ETD,SIN:SIA,HKG:CPA,HND:BAW,DEL:BAW,BOM:VIR,JNB:BAW,CAI:BAW,IST:THY,EDI:BAW,MAN:BAW,AMS:KLM,CDG:AFR,FRA:DLH,MUC:DLH,ZRH:SWR,VIE:AUA,CPH:SAS,MAD:IBE,BCN:BAW,LIS:TAP,ATH:BAW,FCO:BAW,WAW:LOT,PRG:BAW,BUD:BAW,DUB:BAW"},
};

static const std::vector<AirlineInfo> kAirlines = {
	{"DLH", "Lufthansa", "A320,A321", "A359,B748,A346", 0.04f, 0.10f, 0.30f},
	{"BAW", "Speedbird", "A320,A319", "B77W,A388,B789", 0.10f, 0.17f, 0.42f},
	{"VIR", "Virgin", "A320", "A35K,B789", 0.75f, 0.05f, 0.15f},
	{"AAL", "American", "A321", "B772", 0.70f, 0.72f, 0.75f},
	{"UAL", "United", "B739", "B789", 0.05f, 0.13f, 0.35f},
	{"DAL", "Delta", "A320", "A333", 0.05f, 0.15f, 0.35f},
	{"ACA", "Air Canada", "A320", "B789", 0.08f, 0.08f, 0.09f},
	{"UAE", "Emirates", "A320", "A388,B77W", 0.80f, 0.08f, 0.10f},
	{"QTR", "Qatari", "A320", "A359,B788", 0.36f, 0.05f, 0.20f},
	{"ETD", "Etihad", "A320", "B789", 0.60f, 0.50f, 0.30f},
	{"SIA", "Singapore", "A320", "A359", 0.08f, 0.12f, 0.35f},
	{"CPA", "Cathay", "A320", "B77W", 0.0f, 0.38f, 0.35f},
	{"THY", "Turkish", "A321", "B77W", 0.80f, 0.05f, 0.08f},
	{"AFR", "Air France", "A320", "A359", 0.0f, 0.15f, 0.45f},
	{"KLM", "KLM", "E190", "B789", 0.0f, 0.55f, 0.85f},
	{"SWR", "Swiss", "A220", "A333", 0.83f, 0.10f, 0.10f},
	{"AUA", "Austrian", "E195", "B772", 0.78f, 0.06f, 0.13f},
	{"EWG", "Eurowings", "A320", "A333", 0.50f, 0.07f, 0.30f},
	{"IBE", "Iberia", "A320", "A333", 0.85f, 0.15f, 0.12f},
	{"TAP", "Air Portugal", "A320", "A333", 0.0f, 0.45f, 0.25f},
	{"SAS", "Scandinavian", "A320", "A359", 0.05f, 0.10f, 0.35f},
	{"FIN", "Finnair", "A320", "A359", 0.0f, 0.18f, 0.50f},
	{"LOT", "LOT", "E195", "B789", 0.05f, 0.15f, 0.40f},
	{"BCS", "Dahl", "B752", "A306,B763", 0.95f, 0.80f, 0.05f},
	{"UPS", "UPS", "B763", "B748,MD11", 0.30f, 0.20f, 0.10f},
	{"GEC", "Lufthansa Cargo", "B77F", "B77F", 0.04f, 0.10f, 0.30f},
	{"CLX", "Cargolux", "B748", "B748", 0.75f, 0.10f, 0.12f},
};

static const char* kWide[] = {"A359", "A35K", "A346", "A388", "A333", "A306", "B748", "B77W", "B772", "B789", "B788", "B763", "B77F", "MD11"};

const std::vector<AirportInfo>& Airports() { return kAirports; }
const AirportInfo* FindAirport(const std::string& code) {
	for (auto& a : kAirports) if (code == a.code) return &a;
	return nullptr;
}
const AirlineInfo* FindAirline(const std::string& code) {
	for (auto& a : kAirlines) if (code == a.code) return &a;
	return nullptr;
}
bool IsWide(const std::string& t) { for (auto* w : kWide) if (t == w) return true; return false; }

// "N48 21.2 E011 47.2" -> lat, lon
static void LatLon(const std::string& t, double& la, double& lo) {
	auto p = Words(t);
	la = std::atof(p[0].substr(1, 2).c_str()) + std::atof(p[1].c_str()) / 60.0;
	lo = std::atof(p[2].substr(1, 3).c_str()) + std::atof(p[3].c_str()) / 60.0;
	if (p[0][0] == 'S') la = -la;
	if (p[2][0] == 'W') lo = -lo;
}
static V2 ToMap(const AirportInfo& ap, const std::string& t) {
	double oa, oo, a, o;
	LatLon(ap.arp, oa, oo);
	LatLon(t, a, o);
	return V2((o - oo) * std::cos(Rad(oa)) * 111320.0, (a - oa) * 110540.0);
}
static std::map<std::string, V2> Fixes(const AirportInfo& ap, const char* list) {
	std::map<std::string, V2> out;
	for (auto& e : Split(list, ';')) {
		size_t i = e.find(' ');
		out[e.substr(0, i)] = ToMap(ap, e.substr(i + 1));
	}
	return out;
}

int UtcOffset(const AirportInfo& ap, int month, int day) {
	bool summer = (month > 3 && month < 10) || (month == 3 && day >= 25) || (month == 10 && day < 25);
	return ap.utc + (summer ? 1 : 0);
}

void SunDirection(const AirportInfo& ap, double h, int utcOffset, int doy, double out[3]) {
	double decl = Rad(-23.44) * std::cos(2 * PI_ / 365.0 * (doy + 10.0));
	double lat = Rad(ap.lat);
	double utc = h - utcOffset;
	double solar = utc + ap.lon / 15.0;
	double ha = Rad((solar - 12.0) * 15.0);
	double el = std::asin(std::sin(lat) * std::sin(decl) + std::cos(lat) * std::cos(decl) * std::cos(ha));
	double az = std::atan2(std::sin(ha), std::cos(ha) * std::sin(lat) - std::tan(decl) * std::cos(lat)) + PI_;   // from north, clockwise
	out[0] = std::sin(az) * std::cos(el);   // east
	out[1] = std::cos(az) * std::cos(el);   // north
	out[2] = std::sin(el);                  // up
}

// ------------------------------------------------------------------ radio phraseology
static const char* kDig[] = {"zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "niner"};
static const char* Alpha(char c) {
	switch (c) {
	case 'A': return "alfa"; case 'B': return "bravo"; case 'C': return "charlie"; case 'D': return "delta"; case 'E': return "echo";
	case 'F': return "foxtrot"; case 'G': return "golf"; case 'H': return "hotel"; case 'J': return "juliett"; case 'K': return "kilo";
	case 'L': return "lima"; case 'M': return "mike"; case 'N': return "november"; case 'P': return "papa"; case 'Q': return "quebec";
	case 'R': return "romeo"; case 'T': return "tango"; case 'U': return "uniform"; case 'V': return "victor"; case 'W': return "whiskey";
	case 'X': return "x-ray"; case 'Y': return "yankee"; case 'Z': return "zulu";
	}
	return nullptr;
}
std::string Sim::Spell(const std::string& s) {
	std::vector<std::string> out;
	for (char c : s) {
		if (c >= '0' && c <= '9') out.push_back(kDig[c - '0']);
		else if (const char* a = Alpha(c)) out.push_back(a);
		else out.push_back(std::string(1, c));
	}
	return Join(out, " ");
}
std::string Sim::RwySay(const std::string& n) {
	std::string tail;
	if (EndsWith(n, "R")) tail = " right";
	else if (EndsWith(n, "L")) tail = " left";
	else if (EndsWith(n, "C")) tail = " center";
	return Spell(n.substr(0, 2)) + tail;
}
std::string Sim::CallSay(const std::string& tel, const std::string& num) { return tel + " " + Spell(num); }
std::string Sim::Who(const std::string& cs, const std::string& ctl, const Sim& sim) {
	if (ctl.empty() || sim.Local(ctl)) return cs;
	std::string n = ctl == "T" ? "TWR" : (ctl == "G" ? "GND" : (ctl == "C" ? "RDR" : ctl));
	return "(" + n + ") " + cs;
}
std::string Sim::AltSay(double ft, int ta) {
	if (ft >= ta + 1000) return "flight level " + Spell(std::to_string((int)std::lround(ft / 100.0)));
	return Fmt("%d feet", (int)(std::lround(ft / 100.0) * 100));
}
double Sim::Course(const Runway& r) { return Fposmod(Deg(std::atan2(r.ux, r.uy)), 360.0); }
double Sim::Bearing(const V2& a, const V2& b) { V2 d = b - a; return Fposmod(Deg(std::atan2(d.x, d.y)), 360.0); }

bool Sim::RoleHas(const std::string& role, const std::string& ctl) const {
	const std::string& r = role.empty() ? position : role;
	if (r == "tower") return ctl == "T";
	if (r == "ground") return ctl == "G";
	if (r == "both") return ctl == "G" || ctl == "T";
	if (r == "center") return ctl == "C";
	if (r == "all") return ctl == "G" || ctl == "T" || ctl == "C";
	return false;
}
bool Sim::Local(const std::string& ctl) const { return RoleHas(position, ctl); }

double Sim::Rand(double a, double b) { return std::uniform_real_distribution<double>(a, b)(rng); }
int Sim::RandInt(int a, int b) { return std::uniform_int_distribution<int>(a, b)(rng); }

// ------------------------------------------------------------------ loading
bool Sim::Load(const std::string& airport, const std::string& jsonText, const std::string& pos, int traffic, unsigned seed) {
	ap = FindAirport(airport);
	if (!ap) return false;
	JVal D;
	if (!ParseJson(jsonText, D)) return false;
	position = pos;
	trafficLevel = std::max(0, std::min(2, traffic));
	rng.seed(seed);
	humans.clear();
	for (const char* l : {"G", "T", "C"}) if (RoleHas(pos, l)) humans.insert(l);
	// terminal centre
	V2 c; int n = 0;
	for (auto& p : D["tm"].a)
		for (size_t i = 0; i + 1 < p.a.size(); i += 2) { c = c + V2(p.a[i].num(), p.a[i + 1].num()); ++n; }
	terminalCenter = c * (1.0 / std::max(n, 1));
	RW.clear();
	for (auto& r : D["rw"].a) {
		V2 a(r["a"][0].num(), r["a"][1].num()), b(r["b"][0].num(), r["b"][1].num());
		double l = a.dist(b);
		Runway r2; r2.name = r["n2"].str(); r2.x = b.x; r2.y = b.y; r2.ux = (a.x - b.x) / l; r2.uy = (a.y - b.y) / l; r2.len = l; r2.w = r["w"].num();
		Runway r1; r1.name = r["n1"].str(); r1.x = a.x; r1.y = a.y; r1.ux = (b.x - a.x) / l; r1.uy = (b.y - a.y) / l; r1.len = l; r1.w = r2.w;
		RW[r2.name] = r2; RW[r1.name] = r1;
	}
	for (auto& kv : RW) {
		Runway& r = kv.second;
		double s = (terminalCenter.x - r.x) * -r.uy + (terminalCenter.y - r.y) * r.ux;
		r.tside = s > 0 ? 1.0 : (s < 0 ? -1.0 : 0.0);
	}
	routes.clear();
	for (auto& r : Split(ap->routes, ',')) {
		auto kv = Split(r, ':');
		if (kv.size() == 2 && FindAirline(kv[1])) routes.push_back({kv[0], kv[1]});
	}
	BuildGraph(D["tp"]);
	stands.clear();
	for (auto& s : D["st"].a) {
		Stand st; st.p = V2(s[0].num(), s[1].num()); st.name = s[2].str(); st.hdg = s[3].num();
		stands.push_back(st);
	}
	// parked aircraft at every third stand
	parked.clear();
	int i = 0;
	for (auto& s : stands) {
		++i;
		if (i % 3 != 0 || routes.empty()) continue;
		ParkedAircraft pa; pa.p = s.p; pa.hdg = Rad(90.0 - s.hdg); pa.al = routes[i % routes.size()].second; pa.wide = i % 6 == 0;
		parked.push_back(pa);
		s.busy = true;
	}
	ent = Fixes(*ap, ap->ent);
	ex = Fixes(*ap, ap->ex);
	fixes = ent;
	for (auto& kv : ex) fixes[kv.first] = kv.second;
	for (auto& rw : ap->arr) {
		const Runway& r = RW[rw];
		fixes["IF" + rw] = V2(r.x, r.y) - V2(r.ux, r.uy) * 20000.0;
	}
	transition = std::string(ap->code) == "LHR" ? 6000 : 5000;
	P.clear(); C.clear(); score = 0;
	tA = 4.0; tD = 10.0;
	// initial traffic, as in the Godot version
	SpawnArrival(-5200.0);
	SpawnDeparture(true);
	SpawnDeparture(false);
	CenterSpawnArrival(true);
	CenterSpawnArrival(false);
	return true;
}

// ------------------------------------------------------------------ taxi network
void Sim::BuildGraph(const JVal& tp) {
	std::map<std::pair<long, long>, int> ids;
	std::vector<Node> all;
	auto id = [&](long x, long y) {
		auto k = std::make_pair(x, y);
		auto it = ids.find(k);
		if (it != ids.end()) return it->second;
		int n = (int)all.size();
		ids[k] = n;
		all.push_back(Node{V2((double)x, (double)y), {}});
		return n;
	};
	for (auto& t : tp.a) {
		long ax = std::lround(t[0].num()), ay = std::lround(t[1].num()), bx = std::lround(t[2].num()), by = std::lround(t[3].num());
		if (ax == bx && ay == by) continue;
		int a = id(ax, ay), b = id(bx, by);
		all[a].nb.push_back(b); all[b].nb.push_back(a);
	}
	// keep the largest connected component
	std::vector<int> comp(all.size(), -1);
	int best = -1, bestSize = 0, cid = 0;
	for (size_t s = 0; s < all.size(); ++s) {
		if (comp[s] >= 0) continue;
		std::vector<int> q{(int)s}; comp[s] = cid;
		for (size_t i = 0; i < q.size(); ++i)
			for (int nb : all[q[i]].nb) if (comp[nb] < 0) { comp[nb] = cid; q.push_back(nb); }
		if ((int)q.size() > bestSize) { bestSize = (int)q.size(); best = cid; }
		++cid;
	}
	std::vector<int> remap(all.size(), -1);
	graph.clear();
	for (size_t i = 0; i < all.size(); ++i) if (comp[i] == best) { remap[i] = (int)graph.size(); graph.push_back(Node{all[i].p, {}}); }
	for (size_t i = 0; i < all.size(); ++i) {
		if (remap[i] < 0) continue;
		for (int nb : all[i].nb) {
			auto& v = graph[remap[i]].nb;
			if (std::find(v.begin(), v.end(), remap[nb]) == v.end()) v.push_back(remap[nb]);
		}
	}
}

int Sim::Closest(const V2& p) const {
	int best = -1; double bd = 1e300;
	for (size_t i = 0; i < graph.size(); ++i) { double d = graph[i].p.dist(p); if (d < bd) { bd = d; best = (int)i; } }
	return best;
}

std::vector<V2> Sim::Route(const V2& from, const V2& to) const {
	std::vector<V2> out{from};
	int a = Closest(from), b = Closest(to);
	if (a >= 0 && b >= 0) {
		// A*
		std::vector<double> g(graph.size(), 1e300);
		std::vector<int> prev(graph.size(), -1);
		using QE = std::pair<double, int>;
		std::priority_queue<QE, std::vector<QE>, std::greater<QE>> q;
		g[a] = 0; q.push({graph[a].p.dist(graph[b].p), a});
		while (!q.empty()) {
			int u = q.top().second; q.pop();
			if (u == b) break;
			for (int v : graph[u].nb) {
				double ng = g[u] + graph[u].p.dist(graph[v].p);
				if (ng < g[v]) { g[v] = ng; prev[v] = u; q.push({ng + graph[v].p.dist(graph[b].p), v}); }
			}
		}
		std::vector<V2> path;
		if (a == b || prev[b] >= 0) {
			for (int u = b; u >= 0; u = prev[u]) { path.push_back(graph[u].p); if (u == a) break; }
			std::reverse(path.begin(), path.end());
		}
		out.insert(out.end(), path.begin(), path.end());
	}
	out.push_back(to);
	return out;
}

// ------------------------------------------------------------------ spawning
Flight* Sim::NewFlight(bool dep, const RFlight* from) {
	auto f = std::make_unique<Flight>();
	f->id = nextId++;
	if (from) {
		f->cs = from->cs; f->al = from->al; f->tel = from->tel; f->num = from->num; f->dep = false; f->rw = from->rw;
		f->typ = from->typ; f->other = from->other; f->wide = from->wide;
	} else {
		auto& rt = routes[RandInt(0, (int)routes.size() - 1)];
		const AirlineInfo* al = FindAirline(rt.second);
		bool wide = Rand(0, 1) < 0.22;
		auto types = Split(wide ? al->wide : al->narrow, ',');
		f->typ = types[RandInt(0, (int)types.size() - 1)];
		f->wide = IsWide(f->typ);
		std::string num;
		while (true) {
			if (Rand(0, 1) < 0.7) num = std::to_string(RandInt(100, 999));
			else { static const char* L = "ABCDEFGHJKLMNPQRTUVWXYZ"; num = std::to_string(RandInt(10, 99)) + L[RandInt(0, 22)]; }
			bool clash = false;
			for (auto& o : P) if (o->num == num) clash = true;
			for (auto& o : C) if (o->num == num) clash = true;
			if (!clash) break;
		}
		const auto& list = dep ? ap->dep : ap->arr;
		f->cs = rt.second + num; f->al = rt.second; f->tel = al->tel; f->num = num; f->dep = dep;
		f->rw = list[RandInt(0, (int)list.size() - 1)]; f->other = rt.first;
	}
	P.push_back(std::move(f));
	return P.back().get();
}

void Sim::SpawnArrival(double atD, bool cleared, const RFlight* from) {
	if (!from) {
		int finals = 0;
		for (auto& o : P) if (o->st == "final") ++finals;
		if (finals >= 3) return;
	}
	Flight* f = NewFlight(false, from);
	if (!from) {
		for (auto& o : P)
			if (o.get() != f && o->st == "final" && o->rw == f->rw && o->d < atD + 3500.0) { Remove(f); return; }
	}
	f->st = "final"; f->d = atD; f->v = 74.0; f->clr = cleared; f->ctl = "T";
	f->alt = (400.0 - atD) * GS;
	f->lights = true;
	PlaceRwy(*f);
	Say(f->cs, Fmt("%s Tower, %s, established ILS runway %s", ap->name, CallSay(f->tel, f->num).c_str(), RwySay(f->rw).c_str()), "T");
	Changed();
}

void Sim::SpawnDeparture(bool atHold) {
	std::vector<int> freeS;
	for (size_t i = 0; i < stands.size(); ++i) if (!stands[i].busy) freeS.push_back((int)i);
	if (freeS.empty() || routes.empty()) return;
	int si = freeS[RandInt(0, (int)freeS.size() - 1)];
	Flight* f = NewFlight(true, nullptr);
	f->stand = si; stands[si].busy = true;
	f->pos = stands[si].p; f->hdg = Rad(90.0 - stands[si].hdg);
	f->ctl = "G";
	if (atHold) {
		stands[si].busy = false; f->stand = -1;
		f->pos = HoldPoint(f->rw);
		const Runway& r = RW[f->rw];
		f->hdg = std::atan2(-r.ux * r.tside, r.uy * r.tside);
		f->st = "hold"; f->ctl = "T";
		Say(f->cs, Fmt("%s Tower, %s, holding short runway %s, ready for departure", ap->name, CallSay(f->tel, f->num).c_str(), RwySay(f->rw).c_str()), "T");
	} else {
		f->st = "ready_push";
		Say(f->cs, Fmt("%s Ground, %s, stand %s, request pushback", ap->name, CallSay(f->tel, f->num).c_str(), stands[si].name.c_str()), "G");
	}
	Changed();
}

V2 Sim::HoldPoint(const std::string& rw) const {
	const Runway& r = RW.at(rw);
	double side = 95.0 * r.tside;
	return V2(r.x + r.ux * 60.0 - r.uy * side, r.y + r.uy * 60.0 + r.ux * side);
}

// ------------------------------------------------------------------ tower / ground commands
static bool IsTowerCmd(const std::string& c) { return c == "land" || c == "lineup" || c == "takeoff" || c == "go"; }

std::string Sim::Cmd(Flight& f, const std::string& c, const std::string& role) {
	std::string need = IsTowerCmd(c) ? "T" : "G";
	if (!RoleHas(role, need))
		return std::string("(that instruction is for ") + (need == "T" ? "Tower" : "Ground") + " - not your position)";
	auto say = [&](const std::string& m) { Say(f.cs, m, f.ctl); };
	if (c == "land") {
		if (f.st != "final") { say("Unable, we are not on final"); return ""; }
		f.clr = true; say("Cleared to land runway " + RwySay(f.rw));
	} else if (c == "lineup") {
		if (f.st != "hold") { say("Unable, not at the holding point"); return ""; }
		if (RunwayBusy(f.rw, &f)) Scored(-50);
		BeginLineup(f);
		say("Lining up and waiting runway " + RwySay(f.rw));
	} else if (c == "takeoff") {
		if (!(f.st == "hold" || f.st == "lineup" || f.st == "lined")) { say("Unable"); return ""; }
		if (RunwayBusy(f.rw, &f) || ArrivalClose(f.rw)) { Scored(-50); say("Negative, runway is not clear"); return ""; }
		f.clr = true;
		if (f.st == "hold") BeginLineup(f);
		say("Cleared for takeoff runway " + RwySay(f.rw));
	} else if (c == "go") {
		if (f.st != "final") { say("Unable"); return ""; }
		f.st = "goaround"; f.timer = 0; ++goArounds;
		say("Going around");
	} else if (c == "push") {
		if (f.st != "ready_push") { say("Unable"); return ""; }
		f.st = "pushback"; f.timer = 0; Scored(f.ask < 30.0 ? 20 : 5); f.ask = 0;
		say("Pushback approved");
	} else if (c == "taxi") {
		if (f.st != "ready_taxi") { say(f.st != "ready_push" ? "Unable, we are not ready to taxi" : "We need pushback first"); return ""; }
		Scored(f.ask < 30.0 ? 20 : 5);
		StartTaxiOut(f);
		say("Taxi to holding point runway " + RwySay(f.rw));
	} else if (c == "stand") {
		if (f.st != "vacated") { say("Unable"); return ""; }
		Scored(f.ask < 30.0 ? 20 : 5);
		StartTaxiIn(f);
		say("Taxi to stand " + (f.stand >= 0 ? stands[f.stand].name : std::string("")));
	} else if (c == "hold") {
		if (!(f.st == "taxi_in" || f.st == "taxi_out" || f.st == "vacate")) { say("Unable"); return ""; }
		f.held = true; say("Holding position");
	} else if (c == "cont") {
		if (!f.held) { say("Unable"); return ""; }
		f.held = false; say("Continuing taxi");
	}
	Changed();
	return "";
}

std::string Sim::Command(const std::string& cs, const std::string& cmd) {
	Flight* f = FindFlight(cs);
	if (!f) return "(select a flight strip first)";
	return Cmd(*f, cmd, position);
}

bool Sim::RunwayBusy(const std::string& rw, const Flight* me) const {
	for (auto& o : P)
		if (o.get() != me && o->rw == rw && (o->st == "lineup" || o->st == "lined" || o->st == "takeoff" || o->st == "rollout")) return true;
	return false;
}
bool Sim::ArrivalClose(const std::string& rw) const {
	for (auto& o : P) if (o->st == "final" && o->rw == rw && o->d > -2200.0) return true;
	return false;
}

void Sim::BeginLineup(Flight& f) {
	const Runway& r = RW[f.rw];
	V2 p0 = f.pos, c(r.x + r.ux * 60.0, r.y + r.uy * 60.0), e(r.x + r.ux * 140.0, r.y + r.uy * 140.0);
	f.path.clear();
	for (int i = 0; i <= 20; ++i) { double t = i / 20.0; f.path.push_back(p0.lerp(c, t).lerp(c.lerp(e, t), t)); }
	f.s = 0; f.st = "lineup";
}
void Sim::StartTaxiOut(Flight& f) {
	f.st = "taxi_out";
	f.path = Route(f.pos, HoldPoint(f.rw));
	f.s = 0; f.ask = 0;
	if (f.stand >= 0) { stands[f.stand].busy = false; f.stand = -1; }
}
void Sim::StartTaxiIn(Flight& f) {
	if (f.stand < 0) return;
	const Stand& s = stands[f.stand];
	double hd = Rad(90.0 - s.hdg);
	V2 behind = s.p - V2(std::cos(hd), std::sin(hd)) * 45.0;
	f.path = Route(f.pos, behind); f.path.push_back(s.p); f.s = 0;
	f.st = "taxi_in"; f.ask = 0;
}

// AI controllers for the positions nobody works
void Sim::Ai(Flight& f, double dt) {
	f.ask += dt;
	if (f.ask > 60.0 && !f.nagged && Mine(f.ctl) && (f.st == "ready_push" || f.st == "ready_taxi" || f.st == "vacated" || f.st == "hold")) {
		f.nagged = true; Scored(-25);
		Say(f.cs, f.cs + ", still waiting for your instructions", f.ctl);
	}
	if (Mine(f.ctl)) return;
	if (f.st == "ready_push") { if (f.ask > 4.0) { f.st = "pushback"; f.timer = 0; f.ask = 0; Changed(); } }
	else if (f.st == "ready_taxi") { if (f.ask > 3.0) { StartTaxiOut(f); Changed(); } }
	else if (f.st == "vacated") { if (f.ask > 3.0) { StartTaxiIn(f); Changed(); } }
	else if (f.st == "final") { if (!f.clr && f.d > -6500.0 && !RunwayBusy(f.rw, &f)) { f.clr = true; Changed(); } }
	else if (f.st == "hold") {
		bool closeFinal = false;
		for (auto& o : P) if (o.get() != &f && o->rw == f.rw && o->st == "final" && o->d > -3200.0) closeFinal = true;
		if (f.ask > 5.0 && !RunwayBusy(f.rw, &f) && !ArrivalClose(f.rw) && !closeFinal) { f.clr = true; BeginLineup(f); Changed(); }
	}
}

// ------------------------------------------------------------------ simulation
void Sim::Step(double dt) {
	// spawning
	tA -= dt; tD -= dt;
	int n = (int)(P.size() + C.size());
	static const double fac[3] = {1.6, 1.0, 0.65};
	static const int cap[3] = {8, 12, 16};
	if (tA < 0) {
		tA = Rand(110.0, 170.0) * fac[trafficLevel] / ap->arr.size();
		if (n < cap[trafficLevel]) CenterSpawnArrival(false);
	}
	if (tD < 0) {
		tD = Rand(100.0, 150.0) * fac[trafficLevel] / ap->dep.size();
		if (n < cap[trafficLevel]) SpawnDeparture(false);
	}
	// tower / ground
	std::vector<int> ids;
	for (auto& f : P) ids.push_back(f->id);
	for (int id : ids) {
		Flight* f = nullptr;
		for (auto& o : P) if (o->id == id) f = o.get();
		if (!f) continue;
		Ai(*f, dt);
		f = nullptr;
		for (auto& o : P) if (o->id == id) f = o.get();
		if (f) StepFlight(*f, dt);
	}
	// center
	simTime += dt;
	trailT += dt;
	bool mark = trailT > 4.0;
	if (mark) trailT = 0;
	ids.clear();
	for (auto& f : C) ids.push_back(f->id);
	for (int id : ids) {
		RFlight* f = nullptr;
		for (auto& o : C) if (o->id == id) f = o.get();
		if (!f) continue;
		Fly(*f, dt);
		f = nullptr;
		for (auto& o : C) if (o->id == id) f = o.get();
		if (f && mark) {
			f->trail.insert(f->trail.begin(), f->pos);
			if (f->trail.size() > 6) f->trail.pop_back();
		}
	}
	Separation();
}

void Sim::StepFlight(Flight& f, double dt) {
	const Runway& r = RW[f.rw];
	const std::string st = f.st;
	if (st == "final") {
		double target = f.d < -2500.0 ? 72.0 : 68.0;
		f.v = MoveToward(f.v, target, 0.6 * dt);
		f.d += f.v * dt;
		if (!f.clr && f.d > -1200.0) { f.st = "goaround"; f.timer = 0; ++goArounds; Say(f.cs, "No landing clearance, going around", f.ctl); Scored(-25); return; }
		if (f.d > -900.0 && RunwayBusy(f.rw, &f)) { f.st = "goaround"; f.timer = 0; ++goArounds; Say(f.cs, "Runway occupied, going around", f.ctl); Scored(-50); return; }
		double gsAlt = (400.0 - f.d) * GS, vs;
		if (f.alt > 14.0) {
			vs = -f.v * GS + Clamp(gsAlt - f.alt, -5.0, 5.0) * 0.3;
			f.pitch = MoveToward(f.pitch, 2.5, 2.0 * dt);
		} else {
			vs = -Lerp(0.7, f.v * GS, f.alt / 14.0);   // flare
			f.pitch = MoveToward(f.pitch, 5.5, 1.5 * dt);
			f.v = MoveToward(f.v, 64.0, 1.0 * dt);
		}
		f.alt = std::max(f.alt + vs * dt, 0.0);
		if (f.alt <= 0.0) { f.st = "rollout"; ++f.touchdowns; ++landed; Scored(100); Changed(); }
		PlaceRwy(f);
	} else if (st == "rollout") {
		f.pitch = MoveToward(f.pitch, 0.0, 1.4 * dt);
		double decel = f.v > 30.0 ? 2.6 : 1.4;
		f.v = std::max(f.v - decel * dt, 14.0);
		f.d += f.v * dt;
		PlaceRwy(f);
		if (f.v <= 14.0) Vacate(f);
	} else if (st == "vacate" || st == "taxi_in" || st == "taxi_out" || st == "lineup") {
		double spd = st == "vacate" ? 14.0 : (st == "lineup" ? 6.0 : 11.0);
		if (f.held || (st != "lineup" && Blocked(f))) { f.v = MoveToward(f.v, 0.0, 3.0 * dt); f.alt = 0; return; }
		f.v = MoveToward(f.v, spd * Lerp(1.0, 0.45, Turniness(f)), 2.0 * dt);
		if (Advance(f, f.v * dt)) {
			if (st == "vacate") {
				f.v = 0;
				std::vector<int> freeS;
				for (size_t i = 0; i < stands.size(); ++i) if (!stands[i].busy) freeS.push_back((int)i);
				if (freeS.empty()) { Remove(&f); return; }
				int si = freeS[RandInt(0, (int)freeS.size() - 1)];
				stands[si].busy = true; f.stand = si;
				f.st = "vacated"; f.ctl = "G"; f.ask = 0; f.nagged = false;
				f.lights = false;
				Say(f.cs, Fmt("%s Ground, %s, runway %s vacated, request taxi to stand", ap->name, CallSay(f.tel, f.num).c_str(), RwySay(f.rw).c_str()), "G");
			} else if (st == "taxi_in") {
				f.st = "parked"; f.timer = 0; f.v = 0; Scored(30);
			} else if (st == "taxi_out") {
				f.st = "hold"; f.v = 0; f.ctl = "T"; f.ask = 0; f.nagged = false;
				Say(f.cs, Fmt("%s Tower, %s, holding short runway %s, ready for departure", ap->name, CallSay(f.tel, f.num).c_str(), RwySay(f.rw).c_str()), "T");
			} else if (st == "lineup") {
				f.st = f.clr ? "takeoff" : "lined";
				f.d = V2(f.pos.x - r.x, f.pos.y - r.y).dot(V2(r.ux, r.uy));
			}
			Changed();
		}
		f.alt = 0;
	} else if (st == "lined") {
		if (f.clr) { f.st = "takeoff"; Changed(); }
	} else if (st == "takeoff") {
		f.lights = true;
		f.v += (2.3 - f.v * 0.009) * dt;
		f.d += f.v * dt;
		if (f.v > 70.0) f.pitch = MoveToward(f.pitch, 15.0, 3.0 * dt);
		if (f.pitch > 8.0 && f.v > 74.0) {
			f.airborne += dt;
			f.vs = MoveToward(f.vs, 11.0, 4.0 * dt);
			f.alt += f.vs * dt;
			if (f.airborne > 4.0) f.gear = false;
		}
		if (f.alt > 300.0) f.lights = false;
		PlaceRwy(f);
		if (f.alt > 250.0) { Scored(100); ++departed; AddDeparture(f); Remove(&f); }
	} else if (st == "goaround") {
		f.timer += dt;
		f.pitch = MoveToward(f.pitch, 14.0, 3.0 * dt);
		f.v = MoveToward(f.v, 82.0, 1.5 * dt);
		f.vs = MoveToward(f.vs, 12.0, 4.0 * dt);
		f.alt += f.vs * dt;
		f.d += f.v * dt;
		if (f.timer > 5.0) f.gear = false;
		PlaceRwy(f);
		if (f.alt > 400.0) { AddMissed(f); Remove(&f); }
	} else if (st == "pushback") {
		f.timer += dt;
		if (f.timer > 5.0) {
			f.v = -1.4;
			f.pos = f.pos + V2(std::cos(f.hdg), std::sin(f.hdg)) * (f.v * dt);
			f.hdg += dt * 0.035 * ((StrHash(f.cs) % 2 == 0) ? 1.0 : -1.0);
			if (f.timer > 38.0) {
				f.v = 0; f.st = "ready_taxi"; f.ask = 0; f.nagged = false;
				Say(f.cs, "Pushback complete, request taxi", "G");
				Changed();
			}
		}
		f.alt = 0;
	} else if (st == "parked") {
		f.timer += dt;
		if (f.timer > 90.0) { if (f.stand >= 0) stands[f.stand].busy = false; Remove(&f); }
	} else {
		f.alt = 0;
	}
}

void Sim::Vacate(Flight& f) {
	const Runway& r = RW[f.rw];
	double side = r.tside;
	V2 p0(r.x + r.ux * f.d, r.y + r.uy * f.d), c(r.x + r.ux * (f.d + 110.0), r.y + r.uy * (f.d + 110.0));
	int gi = Closest(c + V2(-r.uy, r.ux) * (side * 140.0));
	V2 goal = gi >= 0 ? graph[gi].p : c;
	f.path.clear();
	for (int i = 0; i <= 16; ++i) { double t = i / 16.0; f.path.push_back(p0.lerp(c, t).lerp(c.lerp(goal, t), t)); }
	f.s = 0; f.pos = p0; f.hdg = std::atan2(r.uy, r.ux);
	f.st = "vacate";
	Changed();
}

bool Sim::Advance(Flight& f, double ds) {
	if (f.path.size() < 2) return true;
	f.s += ds;
	double acc = 0;
	for (size_t i = 0; i + 1 < f.path.size(); ++i) {
		double l = f.path[i].dist(f.path[i + 1]);
		if (acc + l >= f.s) {
			double t = (f.s - acc) / std::max(l, 0.001);
			f.pos = f.path[i].lerp(f.path[i + 1], t);
			V2 look = PointAt(f.path, f.s + 14.0);
			double want = look.dist(f.pos) > 1.0 ? (look - f.pos).angle() : f.hdg;
			f.hdg = LerpAngle(f.hdg, want, Clamp(ds * 0.12, 0.0, 1.0));
			return false;
		}
		acc += l;
	}
	f.pos = f.path.back();
	return true;
}

V2 Sim::PointAt(const std::vector<V2>& path, double s) {
	double acc = 0;
	for (size_t i = 0; i + 1 < path.size(); ++i) {
		double l = path[i].dist(path[i + 1]);
		if (acc + l >= s) return path[i].lerp(path[i + 1], (s - acc) / std::max(l, 0.001));
		acc += l;
	}
	return path.empty() ? V2() : path.back();
}

double Sim::Turniness(const Flight& f) const {
	V2 a = PointAt(f.path, f.s + 25.0) - f.pos;
	if (a.length() < 1.0) return 0;
	return Clamp(std::fabs(AngleDiff(f.hdg, a.angle())) / 1.2, 0.0, 1.0);
}

bool Sim::Ahead(const Flight& f, const Flight& o) const {
	V2 d = o.pos - f.pos;
	double l = d.length();
	return l < 75.0 && l > 0.1 && d.normalized().dot(V2(std::cos(f.hdg), std::sin(f.hdg))) > 0.75;
}

bool Sim::Blocked(const Flight& f) const {
	for (auto& op : P) {
		const Flight& o = *op;
		if (&o == &f || o.alt > 1.0 || o.st == "final" || o.st == "goaround" || o.st == "parked" || o.st == "takeoff" || o.st == "rollout") continue;
		if (Ahead(f, o)) {
			if (Ahead(o, f) && (o.st == "taxi_in" || o.st == "taxi_out" || o.st == "vacate") && f.cs < o.cs) continue;
			return true;
		}
	}
	return false;
}

void Sim::PlaceRwy(Flight& f) {
	const Runway& r = RW[f.rw];
	f.pos = V2(r.x + r.ux * f.d, r.y + r.uy * f.d);
	f.hdg = std::atan2(r.uy, r.ux);
}

void Sim::Remove(Flight* f) {
	if (f->stand >= 0 && f->st != "parked") stands[f->stand].busy = false;
	for (size_t i = 0; i < P.size(); ++i) if (P[i].get() == f) { P.erase(P.begin() + i); break; }
	Changed();
}

Flight* Sim::FindFlight(const std::string& cs) { for (auto& f : P) if (f->cs == cs) return f.get(); return nullptr; }
RFlight* Sim::FindRadar(const std::string& cs) { for (auto& f : C) if (f->cs == cs) return f.get(); return nullptr; }

// ------------------------------------------------------------------ typed transmissions
static std::string Normalize(const std::string& raw) {
	std::string s = " " + Lower(raw) + " ";
	s = ReplaceAll(ReplaceAll(ReplaceAll(s, ".", " "), ",", " "), "-", " ");
	static const char* W[][2] = {{"zero", "0"}, {"one", "1"}, {"two", "2"}, {"three", "3"}, {"tree", "3"}, {"four", "4"}, {"five", "5"}, {"fife", "5"},
		{"six", "6"}, {"seven", "7"}, {"eight", "8"}, {"nine", "9"}, {"niner", "9"}};
	for (auto& w : W) {
		std::string a = std::string(" ") + w[0] + " ", b = std::string(" ") + w[1] + " ";
		// repeat so that adjacent words ("two two") are both replaced
		for (int k = 0; k < 2; ++k) s = ReplaceAll(s, a, b);
	}
	static const char* A[][2] = {{"alfa", "a"}, {"alpha", "a"}, {"bravo", "b"}, {"charlie", "c"}, {"delta", "d"}, {"echo", "e"}, {"foxtrot", "f"},
		{"golf", "g"}, {"hotel", "h"}, {"juliett", "j"}, {"juliet", "j"}, {"kilo", "k"}, {"lima", "l"}, {"mike", "m"}, {"november", "n"},
		{"papa", "p"}, {"quebec", "q"}, {"romeo", "r"}, {"tango", "t"}, {"uniform", "u"}, {"victor", "v"}, {"whiskey", "w"}, {"x ray", "x"},
		{"xray", "x"}, {"yankee", "y"}, {"zulu", "z"}};
	// a spelled letter directly after a number belongs to the callsign: "5 1 tango" -> "5 1 t"
	for (auto& w : A) {
		std::string a = std::string(" ") + w[0] + " ";
		size_t i = 0;
		while ((i = s.find(a, i)) != std::string::npos) {
			if (i > 0 && std::isdigit((unsigned char)s[i - 1])) { s.replace(i, a.size(), std::string(" ") + w[1] + " "); }
			++i;
		}
	}
	// join digits separated by blanks: "4 5 6" -> "456"
	std::string o;
	for (size_t i = 0; i < s.size(); ++i) {
		if (s[i] == ' ' && !o.empty() && std::isdigit((unsigned char)o.back())) {
			size_t j = i; while (j < s.size() && s[j] == ' ') ++j;
			if (j < s.size() && std::isdigit((unsigned char)s[j])) { i = j - 1; continue; }
			// a single letter after digits: "51 t " -> "51t "
			if (j + 1 < s.size() && std::isalpha((unsigned char)s[j]) && s[j + 1] == ' ') { i = j - 1; continue; }
		}
		o += s[i];
	}
	return o;
}

static bool HasPhrase(const std::string& s, const char* a, const char* b) {
	return Contains(s, std::string(a) + " " + b) || Contains(s, std::string(a) + b);
}

std::string Sim::ParseTower(const std::string& raw, Flight* selected, const std::string& role) {
	std::string s = Normalize(raw);
	Flight* f = nullptr;
	for (auto& o : P) {
		std::string num = Lower(o->num), cs = Lower(o->cs);
		if (Contains(s, " " + num + " ") || Contains(s, cs) || Contains(s, num)) f = o.get();
	}
	if (!f && selected) f = selected;
	if (!f) return "(no aircraft with that callsign)";
	std::string c;
	if (HasPhrase(s, "go", "around")) c = "go";
	else if (HasPhrase(s, "push", "back")) c = "push";
	else if (Contains(s, "hold position") || Contains(s, "stop")) c = "hold";
	else if (Contains(s, "continue")) c = "cont";
	else if (HasPhrase(s, "line", "up")) c = "lineup";
	else if (HasPhrase(s, "take", "off")) c = "takeoff";
	else if (Contains(s, "taxi") && (Contains(s, "stand") || Contains(s, "gate") || Contains(s, "parking"))) c = "stand";
	else if (Contains(s, "taxi")) c = "taxi";
	else if (Contains(s, "land")) c = "land";
	if (c.empty()) { Say(f->cs, "Say again", f->ctl); return ""; }
	if (c == "land" || c == "lineup" || c == "takeoff" || c == "taxi") {
		auto w = Words(ReplaceAll(s, Lower(f->num), " "));
		std::string rw;
		for (size_t i = 0; i < w.size() && rw.empty(); ++i) {
			const std::string& t = w[i];
			if (t.size() == 2 && AllDigits(t)) {
				rw = t;
				if (i + 1 < w.size()) {
					const std::string& n = w[i + 1];
					if (n == "right" || n == "left" || n == "center" || n == "centre" || n == "r" || n == "l" || n == "c") rw += (char)std::toupper((unsigned char)n[0]);
				}
			} else if (t.size() == 3 && AllDigits(t.substr(0, 2)) && (t[2] == 'r' || t[2] == 'l' || t[2] == 'c')) {
				rw = t.substr(0, 2) + (char)std::toupper((unsigned char)t[2]);
			}
		}
		if (rw.size() >= 2 && RW.count(rw) && rw != f->rw) { Say(f->cs, "Confirm runway? We are for runway " + RwySay(f->rw), f->ctl); return ""; }
	}
	return Cmd(*f, c, role);
}

std::string Sim::Exec(const std::string& t, const std::string& selectedCs) {
	std::string s = " " + Lower(t) + " ";
	auto hit = [&](const std::string& cs, const std::string& num) { return Contains(s, Lower(cs)) || Contains(s, " " + Lower(num) + " "); };
	for (auto& f : C) if (hit(f->cs, f->num)) return ParseCenter(t, f.get(), position);
	for (auto& f : P) if (hit(f->cs, f->num)) return ParseTower(t, f.get(), position);
	if (RFlight* r = FindRadar(selectedCs)) return ParseCenter(t, r, position);
	return ParseTower(t, FindFlight(selectedCs), position);
}

// ------------------------------------------------------------------ center
void Sim::CenterSpawnArrival(bool onDownwind) {
	if (routes.empty() || ent.empty()) return;
	std::vector<std::string> names;
	for (auto& kv : ent) names.push_back(kv.first);
	std::string fx = names[RandInt(0, (int)names.size() - 1)];
	V2 p = ent[fx];
	if (onDownwind) {
		const Runway& r0 = RW[ap->arr[0]];
		V2 u(r0.ux, r0.uy);
		p = V2(r0.x, r0.y) - u * (24000.0 + C.size() * 9000.0) + V2(-u.y, u.x) * (14000.0 * (C.size() % 2 == 0 ? 1.0 : -1.0));
		fx.clear();
	}
	for (auto& o : C) if (o->pos.dist(p) < 16000.0) return;
	auto& rt = routes[RandInt(0, (int)routes.size() - 1)];
	const AirlineInfo* al = FindAirline(rt.second);
	bool wide = Rand(0, 1) < 0.22;
	auto types = Split(wide ? al->wide : al->narrow, ',');
	auto f = std::make_unique<RFlight>();
	f->id = nextId++;
	f->typ = types[RandInt(0, (int)types.size() - 1)];
	std::string num;
	while (true) {
		num = std::to_string(RandInt(100, 999));
		bool clash = false;
		for (auto& o : P) if (o->num == num) clash = true;
		for (auto& o : C) if (o->num == num) clash = true;
		if (!clash) break;
	}
	f->cs = rt.second + num; f->al = rt.second; f->tel = al->tel; f->num = num; f->wide = IsWide(f->typ); f->other = rt.first;
	f->rw = ap->arr[RandInt(0, (int)ap->arr.size() - 1)];
	f->pos = p; f->alt = RandInt(10, 14) * 1000.0; f->spd = 280; f->ts = 280; f->dct = "IF" + f->rw; f->st = "in";
	if (onDownwind) { f->alt = 6000; f->spd = 220; f->ts = 220; f->rw = ap->arr[0]; f->dct = "IF" + f->rw; }
	f->ta = f->alt;
	f->hdg = Bearing(p, fixes[f->dct]);
	RFlight* fp = f.get();
	C.push_back(std::move(f));
	Say(fp->cs, Fmt("%s Radar, %s, %s, %s", ap->name, CallSay(fp->tel, fp->num).c_str(), AltSay(fp->alt, transition).c_str(),
		fx.empty() ? "on downwind" : ("inbound " + fx).c_str()), "C");
	Changed();
}

void Sim::AddDeparture(const Flight& t) {
	const Runway& r = RW[t.rw];
	std::vector<std::string> names;
	for (auto& kv : ex) names.push_back(kv.first);
	auto f = std::make_unique<RFlight>();
	f->id = nextId++;
	f->cs = t.cs; f->al = t.al; f->tel = t.tel; f->num = t.num; f->typ = t.typ; f->wide = t.wide; f->other = t.other; f->dep = true; f->rw = t.rw;
	f->pos = t.pos; f->alt = t.alt * 3.281; f->hdg = Course(r); f->spd = 170; f->ta = 5000; f->th = Course(r); f->ts = 250; f->st = "dep";
	f->exit = names.empty() ? "" : (t.other.empty() ? names[RandInt(0, (int)names.size() - 1)] : names[StrHash(t.other) % names.size()]);
	RFlight* fp = f.get();
	C.push_back(std::move(f));
	Say(fp->cs, Fmt("%s Radar, %s, passing %s climbing %s, departing via %s", ap->name, CallSay(fp->tel, fp->num).c_str(),
		AltSay(fp->alt, transition).c_str(), AltSay(5000, transition).c_str(), fp->exit.c_str()), "C");
	Changed();
}

void Sim::AddMissed(const Flight& t) {
	const Runway& r = RW[t.rw];
	auto f = std::make_unique<RFlight>();
	f->id = nextId++;
	f->cs = t.cs; f->al = t.al; f->tel = t.tel; f->num = t.num; f->typ = t.typ; f->wide = t.wide; f->other = t.other; f->dep = false; f->rw = t.rw;
	f->pos = t.pos; f->alt = t.alt * 3.281; f->hdg = Course(r); f->spd = 160; f->ta = std::string(ap->code) != "LHR" ? 3000 : 4000;
	f->th = Course(r); f->ts = 200; f->st = "in"; f->rc = true;
	RFlight* fp = f.get();
	C.push_back(std::move(f));
	Say(fp->cs, Fmt("%s Radar, %s, missed approach, climbing %s", ap->name, CallSay(fp->tel, fp->num).c_str(), AltSay(fp->ta, transition).c_str()), "C");
	Changed();
}

void Sim::CenterAi(RFlight& f) {
	if (Mine("C")) return;
	f.rc = true;
	if (f.dep) {
		if (f.alt > 2500.0) {
			f.ta = 11000; f.ts = 280;
			if (f.dct.empty() && !f.passed && ex.count(f.exit)) f.dct = f.exit;
		}
		if (f.alt >= 9500.0 && f.pos.length() > 25000.0) RemoveRadar(&f);
		return;
	}
	V2 fp = fixes["IF" + f.rw];
	double d = f.pos.dist(fp);
	if (!f.cleared) {
		if (f.dct.empty() || !StartsWith(f.dct, "IF")) f.dct = "IF" + f.rw;
		f.ta = d > 35000.0 ? 7000.0 : (std::string(ap->code) != "LHR" ? 4000.0 : 5000.0);
		f.ts = d > 30000.0 ? 250.0 : 210.0;
		bool first = true, gapOk = true;
		int rank = 0;
		for (auto& op : C) {
			const RFlight& o = *op;
			if (&o == &f || o.dep || o.rw != f.rw) continue;
			if (!o.cleared && o.pos.dist(fp) < d) { first = false; ++rank; }
			if (o.cleared && o.pos.dist(f.pos) < 7000.0 && std::fabs(o.alt - f.alt) < 1500.0) gapOk = false;
			if (o.cleared && !o.ils && o.pos.dist(fp) < 4000.0) gapOk = false;
		}
		if (!first) {
			f.ts = d > 20000.0 ? 200.0 : 180.0;
			if (d < 30000.0) f.ta += 1000.0 * std::min(rank, 4);   // stack the waiting aircraft 1000 ft apart
			if (d < 14000.0) f.orbit = true;
		} else if (d < 24000.0 && gapOk) {
			f.orbit = false; f.cleared = true;
		} else if (d < 14000.0) {
			f.orbit = true;
		}
	}
	if (f.ils) f.twr = true;
}

void Sim::Fly(RFlight& f, double dt) {
	f.ask += dt;
	const int id = f.id;
	const std::string cs = f.cs;
	CenterAi(f);   // may remove f
	if (!FindRadar(cs) || FindRadar(cs)->id != id) return;
	const Runway& r = RW[f.rw];
	V2 thr(r.x, r.y), u(r.ux, r.uy);
	V2 rel = f.pos - thr;
	double along = rel.dot(u), cross = rel.dot(V2(-u.y, u.x));
	double crs = Course(r);
	if (f.ils) {
		f.th = Fposmod(crs + Clamp(cross * 0.03, -25.0, 25.0), 360.0);
	} else if (f.cleared && StartsWith(f.dct, "IF")) {
		// intercept the localizer at up to 40 degrees; too close in: fly out to the IF first (with hysteresis)
		if (!f.outbound && along > -11000.0) f.outbound = true;
		if (f.outbound && along < -19500.0) f.outbound = false;
		if (f.outbound) f.th = Bearing(f.pos, thr - u * 21000.0);
		else f.th = Fposmod(crs + Clamp(cross * 0.012, -40.0, 40.0), 360.0);
	} else if (!f.dct.empty() && fixes.count(f.dct)) {
		V2 fp = fixes[f.dct];
		if (f.pos.dist(fp) < 1500.0) {
			if (StartsWith(f.dct, "IF") && !f.cleared) f.orbit = true;
			f.th = f.hdg;
			if (!StartsWith(f.dct, "IF")) { f.dct.clear(); f.passed = true; }
		} else f.th = Bearing(f.pos, fp);
	}
	if (f.orbit && !f.cleared) f.th = Fposmod(f.hdg + 30.0, 360.0);
	if (f.th >= 0.0) {
		double diff = Wrapf(f.th - f.hdg, -180.0, 180.0);
		f.hdg = Fposmod(f.hdg + Clamp(diff, -3.0 * dt, 3.0 * dt), 360.0);
	}
	if (f.cleared && !f.ils && along < -2500.0 && along > -40000.0 && std::fabs(cross) < 1200.0 && std::fabs(Wrapf(f.hdg - crs, -180.0, 180.0)) < 60.0) {
		f.ils = true; f.orbit = false; f.dct.clear();
		Say(f.cs, "Established localizer runway " + RwySay(f.rw), "C");
		Changed();
	}
	if (f.ils) {
		double gs = (300.0 - along) * GS * 3.281 + 50.0;
		if (f.alt >= gs - 50.0) { f.ta = std::min(f.ta, gs); f.alt = MoveToward(f.alt, gs, 40.0 * dt); }
		f.ts = std::min(f.ts, 160.0);
	} else {
		double rate = f.ta > f.alt ? 42.0 : 33.0;
		f.alt = MoveToward(f.alt, f.ta, rate * dt);
	}
	f.spd = MoveToward(f.spd, f.ts, 1.2 * dt);
	double h = Rad(f.hdg);
	f.pos = f.pos + V2(std::sin(h), std::cos(h)) * (f.spd * KT * dt);
	// hand-off to tower on final
	if (f.ils && -along < 9000.0) {
		if (!f.twr && -along > 6000.0) {
			// wait for the hand-off a little longer
		} else {
			if (!f.twr) { Scored(-20); Say(f.cs, "Switching to tower", "C"); }
			RFlight copy = f;
			RemoveRadar(&f);
			SpawnArrival(along, false, &copy);
			Scored(10);
			return;
		}
	}
	if (f.dep) {
		double dist = f.pos.length();
		if (f.ask > 8.0 && !f.rc && f.called < 1.0) f.called = 1.0;
		if (dist > 130000.0) { Scored(-30); Say(f.cs, "(left the sector without hand-off)", "C"); RemoveRadar(&f); }
	} else if (f.pos.length() > 160000.0) {
		RemoveRadar(&f);
	}
}

void Sim::Separation() {
	std::set<std::string> now;
	for (auto& f : C) f->conflict = false;
	for (size_t i = 0; i < C.size(); ++i)
		for (size_t j = i + 1; j < C.size(); ++j) {
			RFlight& a = *C[i]; RFlight& b = *C[j];
			if (a.ils && b.ils && a.rw != b.rw) continue;   // independent parallel approaches
			double lim = (a.ils && b.ils && a.rw == b.rw) ? 4630.0 : 5556.0;
			if (a.pos.dist(b.pos) < lim && std::fabs(a.alt - b.alt) < 950.0) {
				a.conflict = b.conflict = true;
				std::string k = a.cs + b.cs;
				now.insert(k);
				auto last = lastConflict.find(k);
				bool fresh = last == lastConflict.end() || simTime - last->second > 30.0;
				lastConflict[k] = simTime;
				if (!conflictPairs.count(k) && fresh) {
					++stcaCount;
					if (Mine("C")) { Scored(-100); Say("STCA", "Separation lost: " + a.cs + " / " + b.cs, "C"); }
				}
			}
		}
	conflictPairs = now;
}

void Sim::RemoveRadar(RFlight* f) {
	for (size_t i = 0; i < C.size(); ++i) if (C[i].get() == f) { C.erase(C.begin() + i); break; }
	Changed();
}

// "DLH123 turn left heading 250 descend 5000 speed 210", "direct ROKIL", "cleared ILS", "contact tower"
std::string Sim::ParseCenter(const std::string& raw, RFlight* selected, const std::string& role) {
	std::string s = " " + ReplaceAll(ReplaceAll(Lower(raw), ",", " "), ".", " ") + " ";
	RFlight* f = nullptr;
	for (auto& o : C) if (Contains(s, Lower(o->cs)) || Contains(s, " " + Lower(o->num) + " ")) f = o.get();
	if (!f && selected) f = selected;
	if (!f) return "?";
	if (!RoleHas(role, "C")) return "(that aircraft is with the radar controller)";
	auto w = Words(s);
	auto after = [&](size_t i) -> std::string { return i + 1 < w.size() ? w[i + 1] : std::string(); };
	std::vector<std::string> parts;
	if (Contains(s, "radar contact") || Contains(s, "identified")) { f->rc = true; parts.push_back("radar contact"); Scored(3); }
	for (size_t i = 0; i < w.size(); ++i) {
		if (w[i] == "direct" || w[i] == "proceed") {
			std::string n = after(i);
			if (n == "to") n = i + 2 < w.size() ? w[i + 2] : "";
			if (n.size() >= 2 && n.size() <= 6) {
				std::string name = Upper(n);
				if (fixes.count(name)) { f->dct = name; f->orbit = false; f->ils = false; f->th = -1; parts.push_back("direct " + name); }
				else parts.push_back("unable, unknown point " + name);
			}
			break;
		}
	}
	for (size_t i = 0; i < w.size(); ++i) {
		if (w[i] == "heading" && AllDigits(after(i)) && after(i).size() <= 3) {
			f->th = Fposmod(std::atof(after(i).c_str()), 360.0); f->dct.clear(); f->orbit = false; f->ils = false;
			std::string turn = Wrapf(f->th - f->hdg, -180.0, 180.0) < 0 ? "left" : "right";
			if (Contains(s, "left")) turn = "left";
			if (Contains(s, "right")) turn = "right";
			parts.push_back(Fmt("%s heading %03d", turn.c_str(), (int)f->th));
			break;
		}
	}
	double alt = -1;
	for (size_t i = 0; i < w.size() && alt < 0; ++i) {
		if (w[i] == "fl" && AllDigits(after(i)) && after(i).size() >= 2 && after(i).size() <= 3) alt = std::atof(after(i).c_str()) * 100;
		else if (w[i].size() > 2 && StartsWith(w[i], "fl") && AllDigits(w[i].substr(2)) && w[i].size() <= 5) alt = std::atof(w[i].substr(2).c_str()) * 100;
		else if (w[i] == "flight" && after(i) == "level" && i + 2 < w.size() && AllDigits(w[i + 2])) alt = std::atof(w[i + 2].c_str()) * 100;
	}
	if (alt < 0) {
		for (size_t i = 0; i < w.size() && alt < 0; ++i) {
			if (w[i] == "climb" || w[i] == "descend" || w[i] == "altitude" || w[i] == "maintain") {
				size_t j = i + 1;
				if (j + 1 < w.size() && w[j] == "and" && w[j + 1] == "maintain") j += 2;
				if (j < w.size() && w[j] == "to") ++j;
				if (j < w.size() && AllDigits(w[j]) && w[j].size() >= 3 && w[j].size() <= 5) alt = std::atof(w[j].c_str());
			}
		}
	}
	if (alt > 0) {
		if (f->ils) parts.push_back("unable, established on the localizer");
		else {
			alt = Clamp(std::round(alt / 100.0) * 100.0, 2000.0, 41000.0);
			parts.push_back((alt > f->alt ? "climb " : "descend ") + AltSay(alt, transition));
			f->ta = alt;
		}
	}
	for (size_t i = 0; i < w.size(); ++i)
		if (w[i] == "speed" && AllDigits(after(i)) && after(i).size() == 3) {
			f->ts = Clamp(std::atof(after(i).c_str()), 140.0, 340.0);
			parts.push_back(Fmt("speed %d knots", (int)f->ts));
			break;
		}
	for (size_t i = 0; i < w.size(); ++i) {
		if (w[i] != "cleared") continue;
		size_t j = i + 1;
		if (j < w.size() && w[j] == "for") ++j;
		if (j < w.size() && w[j] == "the") ++j;
		if (j < w.size() && w[j] == "ils" && !f->dep) { f->cleared = true; f->orbit = false; parts.push_back("cleared ILS runway " + RwySay(f->rw)); }
		break;
	}
	if (Contains(s, "contact tower") && !f->dep) {
		if (f->ils) { f->twr = true; parts.push_back("contact tower"); Scored(5); }
		else parts.push_back("unable, not established");
	}
	if ((Contains(s, "next sector") || Contains(s, "contact radar") || Contains(s, "contact center")) && f->dep) {
		if (f->alt >= 9500.0 && f->pos.length() > 25000.0) {
			parts.push_back("contact next sector, goodbye");
			Say(f->cs, Join(parts, ", "), "C");
			Scored(40);
			RemoveRadar(f);
			return "";
		}
		parts.push_back("unable, too early for hand-off");
	}
	if (parts.empty()) Say(f->cs, "Say again", "C");
	else { Say(f->cs, Join(parts, ", "), "C"); Scored(1); }
	Changed();
	return "";
}

} // namespace atc
