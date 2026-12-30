// Settings chosen in the main menu, kept in GameUserSettings.ini between sessions.
#pragma once
#include "CoreMinimal.h"

struct FATCSettings
{
	FString Airport = TEXT("MUC");
	FString Position = TEXT("tower");   // tower | ground | both | center | all
	int32 Traffic = 1;                  // 0 light, 1 normal, 2 busy
	int32 Quality = 0;                  // 0 epic, 1 high, 2 medium
	FString IonToken;                   // Cesium ion access token (Google Photorealistic 3D Tiles via ion)
	FString GoogleKey;                  // optional: Google Map Tiles API key (direct)

	void Load();
	void Save() const;
	static FATCSettings& Get();
};
