#include "Json.h"
#include <cmath>
#include <cstdio>
#include <cstdlib>

namespace atc {

const JVal& JVal::operator[](const std::string& k) const {
	static JVal none;
	if (kind != Obj) return none;
	auto it = o.find(k);
	return it == o.end() ? none : it->second;
}

std::string JVal::str() const {
	if (kind == Str) return s;
	if (kind == Num) {
		char buf[64];
		if (std::floor(n) == n && std::fabs(n) < 1e15) std::snprintf(buf, sizeof buf, "%lld", (long long)n);
		else std::snprintf(buf, sizeof buf, "%g", n);
		return buf;
	}
	if (kind == Bool) return b ? "true" : "false";
	return "";
}

namespace {
struct P {
	const std::string& t;
	size_t i = 0;
	bool ok = true;
	explicit P(const std::string& s) : t(s) {}
	void ws() { while (i < t.size() && (t[i] == ' ' || t[i] == '\n' || t[i] == '\r' || t[i] == '\t')) ++i; }
	bool lit(const char* w) {
		size_t n = 0; while (w[n]) ++n;
		if (t.compare(i, n, w) == 0) { i += n; return true; }
		return false;
	}
	std::string string_() {
		std::string out;
		++i; // opening quote
		while (i < t.size() && t[i] != '"') {
			char c = t[i++];
			if (c == '\\' && i < t.size()) {
				char e = t[i++];
				switch (e) {
				case 'n': out += '\n'; break;
				case 't': out += '\t'; break;
				case 'r': out += '\r'; break;
				case 'b': out += '\b'; break;
				case 'f': out += '\f'; break;
				case 'u': {
					unsigned cp = (unsigned)std::strtoul(t.substr(i, 4).c_str(), nullptr, 16);
					i += 4;
					if (cp < 0x80) out += (char)cp;
					else if (cp < 0x800) { out += (char)(0xC0 | (cp >> 6)); out += (char)(0x80 | (cp & 0x3F)); }
					else { out += (char)(0xE0 | (cp >> 12)); out += (char)(0x80 | ((cp >> 6) & 0x3F)); out += (char)(0x80 | (cp & 0x3F)); }
					break;
				}
				default: out += e;
				}
			} else out += c;
		}
		if (i >= t.size()) { ok = false; return out; }
		++i;
		return out;
	}
	void value(JVal& v) {
		ws();
		if (i >= t.size()) { ok = false; return; }
		char c = t[i];
		if (c == '{') {
			v.kind = JVal::Obj; ++i; ws();
			if (i < t.size() && t[i] == '}') { ++i; return; }
			while (ok) {
				ws();
				if (i >= t.size() || t[i] != '"') { ok = false; return; }
				std::string k = string_();
				ws();
				if (i >= t.size() || t[i] != ':') { ok = false; return; }
				++i;
				value(v.o[k]);
				ws();
				if (i < t.size() && t[i] == ',') { ++i; continue; }
				if (i < t.size() && t[i] == '}') { ++i; return; }
				ok = false;
			}
		} else if (c == '[') {
			v.kind = JVal::Arr; ++i; ws();
			if (i < t.size() && t[i] == ']') { ++i; return; }
			while (ok) {
				v.a.emplace_back();
				value(v.a.back());
				ws();
				if (i < t.size() && t[i] == ',') { ++i; continue; }
				if (i < t.size() && t[i] == ']') { ++i; return; }
				ok = false;
			}
		} else if (c == '"') {
			v.kind = JVal::Str; v.s = string_();
		} else if (lit("true")) { v.kind = JVal::Bool; v.b = true; }
		else if (lit("false")) { v.kind = JVal::Bool; v.b = false; }
		else if (lit("null")) { v.kind = JVal::Null; }
		else {
			char* end = nullptr;
			v.n = std::strtod(t.c_str() + i, &end);
			if (end == t.c_str() + i) { ok = false; return; }
			v.kind = JVal::Num;
			i = (size_t)(end - t.c_str());
		}
	}
};
} // namespace

bool ParseJson(const std::string& text, JVal& out) {
	P p(text);
	out = JVal();
	p.value(out);
	if (!p.ok) out = JVal();
	return p.ok;
}

} // namespace atc
