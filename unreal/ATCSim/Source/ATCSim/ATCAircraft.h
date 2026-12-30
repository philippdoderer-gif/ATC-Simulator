// Visual aircraft built from engine primitives (fuselage, wings, tail, engines, gear) with lights.
// Replace with imported models later: only Setup() and the component layout depend on the shapes.
#pragma once
#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "ATCAircraft.generated.h"

class UStaticMeshComponent;
class UPointLightComponent;
class USpotLightComponent;
class UMaterialInstanceDynamic;

UCLASS()
class ATCSIM_API AATCAircraft : public AActor
{
	GENERATED_BODY()
public:
	AATCAircraft();
	void Setup(const FLinearColor& Tail, bool bWide);
	void SetGear(bool bDown);
	void SetLandingLights(bool bOn);
	void SetNight(float Night);
	void SetPitch(float Degrees);
	virtual void Tick(float DeltaSeconds) override;

	FString Callsign;
	bool bGearDown = true;
	bool bLandingLights = false;

private:
	UStaticMeshComponent* Part(const TCHAR* Shape, const FVector& Pos, const FRotator& Rot, const FVector& Size, UMaterialInstanceDynamic* Mat);
	UPointLightComponent* Lamp(const FVector& Pos, const FLinearColor& C, float Intensity, float Radius);

	UPROPERTY() USceneComponent* Body = nullptr;
	UPROPERTY() TArray<UStaticMeshComponent*> Gear;
	UPROPERTY() TArray<UPointLightComponent*> Beacons;
	UPROPERTY() TArray<UPointLightComponent*> Strobes;
	UPROPERTY() TArray<UPointLightComponent*> NavLights;
	UPROPERTY() USpotLightComponent* Landing = nullptr;
	float Clock = 0.f;
	float NightK = 0.f;
};
