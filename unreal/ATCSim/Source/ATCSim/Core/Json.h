// Minimal JSON reader (objects, arrays, numbers, strings, true/false/null). No exceptions, no RTTI.
#pragma once
#include <map>
#include <memory>
#include <string>
#include <vector>

namespace atc {

struct JVal {
	enum Kind { Null, Bool, Num, Str, Arr, Obj } kind = Null;
	bool b = false;
	double n = 0.0;
	std::string s;
	std::vector<JVal> a;
	std::map<std::string, JVal> o;

	const JVal& operator[](const std::string& k) const;
	const JVal& operator[](size_t i) const { static JVal none; return i < a.size() ? a[i] : none; }
	size_t size() const { return kind == Arr ? a.size() : (kind == Obj ? o.size() : 0); }
	bool has(const std::string& k) const { return kind == Obj && o.count(k) > 0; }
	double num(double def = 0.0) const { return kind == Num ? n : def; }
	std::string str() const;   // strings as is, numbers formatted like Godot's str()
};

// Parses text; returns false on a syntax error (out stays Null).
bool ParseJson(const std::string& text, JVal& out);

} // namespace atc
