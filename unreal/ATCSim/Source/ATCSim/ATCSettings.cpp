#include "ATCSettings.h"
#include "Misc/ConfigCacheIni.h"
#include "HAL/PlatformMisc.h"

static const TCHAR* GSection = TEXT("ATCSim");

FATCSettings& FATCSettings::Get()
{
	static FATCSettings S;
	static bool bLoaded = false;
	if (!bLoaded)
	{
		bLoaded = true;
		S.Load();
	}
	return S;
}

void FATCSettings::Load()
{
	if (!GConfig) return;
	GConfig->GetString(GSection, TEXT("Airport"), Airport, GGameUserSettingsIni);
	GConfig->GetString(GSection, TEXT("Position"), Position, GGameUserSettingsIni);
	GConfig->GetInt(GSection, TEXT("Traffic"), Traffic, GGameUserSettingsIni);
	if (!GConfig->GetInt(GSection, TEXT("Quality"), Quality, GGameUserSettingsIni))
	{
		// first start: integrated graphics get the light laptop preset
		const FString Gpu = FPlatformMisc::GetPrimaryGPUBrand();
		const bool bIntegrated = Gpu.Contains(TEXT("Intel")) && !Gpu.Contains(TEXT("Arc"));
		Quality = bIntegrated ? 2 : 0;
	}
	GConfig->GetInt(GSection, TEXT("Scenery"), Scenery, GGameUserSettingsIni);
	GConfig->GetString(GSection, TEXT("IonToken"), IonToken, GGameUserSettingsIni);
	GConfig->GetString(GSection, TEXT("GoogleKey"), GoogleKey, GGameUserSettingsIni);
}

void FATCSettings::Save() const
{
	if (!GConfig) return;
	GConfig->SetString(GSection, TEXT("Airport"), *Airport, GGameUserSettingsIni);
	GConfig->SetString(GSection, TEXT("Position"), *Position, GGameUserSettingsIni);
	GConfig->SetInt(GSection, TEXT("Traffic"), Traffic, GGameUserSettingsIni);
	GConfig->SetInt(GSection, TEXT("Quality"), Quality, GGameUserSettingsIni);
	GConfig->SetInt(GSection, TEXT("Scenery"), Scenery, GGameUserSettingsIni);
	GConfig->SetString(GSection, TEXT("IonToken"), *IonToken, GGameUserSettingsIni);
	GConfig->SetString(GSection, TEXT("GoogleKey"), *GoogleKey, GGameUserSettingsIni);
	GConfig->Flush(false, GGameUserSettingsIni);
}
