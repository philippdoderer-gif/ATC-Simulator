// String conversion between the simulation core (UTF-8 std::string) and Unreal.
#pragma once
#include "CoreMinimal.h"
#include <string>

inline FString AtcToF(const std::string& S) { return FString(UTF8_TO_TCHAR(S.c_str())); }
inline std::string AtcToS(const FString& S) { return std::string(TCHAR_TO_UTF8(*S)); }
