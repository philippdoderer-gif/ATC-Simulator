// Owns the simulation and builds the scene: Cesium georeference, the hand-built airport (AATCAirport) on Cesium World
// Terrain with aerial imagery - or, as an option, Google Photorealistic 3D Tiles of the real airport -
// sky atmosphere, sun and moon, volumetric clouds, height fog, post process, aircraft actors, rain, HUD and menu.
#pragma once
#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "AtcCore.h"
#include "ATCWorld.generated.h"

class AATCAircraft;
class AATCAirport;
class ACesiumGeoreference;
class ACesium3DTileset;
class ADirectionalLight;
class ASkyLight;
class AExponentialHeightFog;
class AVolumetricCloud;
class APostProcessVolume;
class UInstancedStaticMeshComponent;
class SATCHud;
class SATCMenu;
class SWidget;

UCLASS()
class ATCSIM_API AATCWorld : public AActor
{
	GENERATED_BODY()
public:
	AATCWorld();
	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;
	virtual void Tick(float DeltaSeconds) override;

	static AATCWorld* Get(const UObject* WorldContext);

	void ShowMenu();
	void StartGame();
	void BackToMenu();
	bool IsRunning() const { return bRunning; }

	// map metres (x east, y north, h above ground) -> Unreal world position (cm)
	FVector MapToWorld(double X, double Y, double H) const;
	// world position -> map metres
	FVector2D WorldToMap(const FVector& P) const;
	FVector East() const { return E; }
	FVector North() const { return N; }
	FVector Up() const { return U; }
	FVector TowerEye() const;
	// compass yaw (deg) and pitch (deg) -> world rotation
	FRotator ViewRotation(double YawDeg, double PitchDeg) const;

	// HUD actions
	void Transmit(const FString& Text);
	void QuickCommand(const FString& Cmd);
	void Select(const FString& Callsign);
	FString Selected() const { return SelectedCs; }
	AATCAircraft* SelectedActor() const;
	FString PickAt(const FVector& WorldOrigin, const FVector& WorldDir) const;

	void SetHour(float H) { Hour = H; bLiveTime = false; ApplyConditions(); }
	void SetLiveTime(bool b) { bLiveTime = b; ApplyConditions(); }
	void SetWeather(int32 W) { Weather = W; ApplyConditions(); }
	float GetHour() const { return Hour; }
	bool GetLiveTime() const { return bLiveTime; }
	int32 GetWeather() const { return Weather; }
	FString StatusLine() const;

	atc::Sim Sim;
	TArray<TPair<FString, FString>> Log;   // who, text
	int32 LogSerial = 0;                    // bumps when the log changes
	int32 StripSerial = 0;                  // bumps when flights change
	bool bTilesReady = false;
	bool bTrack = false;    // binoculars: camera follows the selected aircraft
	bool bRadar = false;    // radar scope shown
	FString TilesMessage;

private:
	void SetupGeoreference();
	void SetupTiles();
	void SetupModelled(const FString& LayoutJson);
	void SetupTerrain();
	void SpawnFlatGround();
	void SetupEnvironment();
	void ApplyConditions();
	void ApplyQuality();
	void CalibrateGround();
	// real ground height (m above the georeference origin) at a map position, traced on the 3D tiles and cached
	double GroundAt(double X, double Y);
	FVector MapToWorldAbs(double X, double Y, double HAbs) const { return O + (E * X + N * Y + U * HAbs) * 100.0; }
	void SyncAircraft(float Dt);
	void UpdateRain(float Dt);
	void AddLog(const FString& Who, const FString& Text);
	void ShowWidget(TSharedPtr<SWidget> W);
	void HideWidgets();

	const atc::AirportInfo* Ap = nullptr;
	bool bRunning = false;
	FVector O = FVector::ZeroVector, E = FVector::ForwardVector, N = -FVector::RightVector, U = FVector::UpVector;
	double GroundOffset = 0.0;    // metres between the georeference height and the real ground
	int32 GroundTries = 0;
	float GroundTimer = 0.f;
	bool bGroundFound = false;
	float RecalTimer = 0.f;
	int32 Recalibrations = 0;
	TMap<FIntPoint, FVector2D> GroundCache;   // cell -> (height, time traced)

	float Hour = 12.f;
	bool bLiveTime = true;
	int32 Weather = 1;            // 0 clear, 1 few clouds, 2 overcast, 3 rain, 4 fog
	float Night = 0.f;
	float ConditionsTimer = 0.f;
	FString SelectedCs;

	UPROPERTY() ACesiumGeoreference* Geo = nullptr;
	UPROPERTY() ACesium3DTileset* Tiles = nullptr;
	UPROPERTY() AATCAirport* Airport = nullptr;
	bool bModelled = false;              // hand-built airport (else Google 3D tiles)
	FVector4 Field = FVector4(0, 0, 0, 0);   // airfield rectangle in map metres (x0, y0, x1, y1)
	UPROPERTY() ADirectionalLight* Sun = nullptr;
	UPROPERTY() ADirectionalLight* Moon = nullptr;
	UPROPERTY() ASkyLight* SkyLight = nullptr;
	UPROPERTY() AExponentialHeightFog* Fog = nullptr;
	UPROPERTY() AVolumetricCloud* Clouds = nullptr;
	UPROPERTY() APostProcessVolume* Post = nullptr;
	UPROPERTY() AActor* FlatGround = nullptr;
	UPROPERTY() UInstancedStaticMeshComponent* Rain = nullptr;
	UPROPERTY() TMap<FString, AATCAircraft*> Actors;   // by callsign
	UPROPERTY() TArray<AATCAircraft*> Parked;
	TArray<FVector> RainDrops;

	TSharedPtr<SATCHud> Hud;
	TSharedPtr<SATCMenu> Menu;
	TArray<TSharedPtr<SWidget>> Shown;
};
