// The hand-built airport: procedural meshes for pavement, markings, buildings, jet bridges and the tower (built by
// atc::BuildAirport from the airport layout and the OpenStreetMap buildings), instanced runway / taxiway lights and
// cars, and floodlights at night. Materials come from /Game/ATC/Materials (made by Content/Python/init_unreal.py when
// the editor starts); without them a plain coloured fallback is used.
#pragma once
#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "ATCAirport.generated.h"

namespace atc { struct AirportScene; }
class UProceduralMeshComponent;
class UInstancedStaticMeshComponent;
class UMaterialInstanceDynamic;
class UMaterialInterface;
class USpotLightComponent;

UCLASS()
class ATCSIM_API AATCAirport : public AActor
{
	GENERATED_BODY()
public:
	AATCAirport();
	// E, N, U: world directions of map east, north and up (unit vectors); the actor sits at the map origin on the ground
	void Build(const atc::AirportScene& S, const FVector& E, const FVector& N, const FVector& U);
	void SetNight(float Night);
	bool HasMaterials() const { return bHasMaterials; }

private:
	UMaterialInterface* Mat(const TCHAR* Name, const FLinearColor& Fallback, bool bDynamic = false);

	UPROPERTY() UProceduralMeshComponent* Mesh = nullptr;
	UPROPERTY() UInstancedStaticMeshComponent* Lamps = nullptr;
	UPROPERTY() UInstancedStaticMeshComponent* Cars = nullptr;
	UPROPERTY() TArray<UMaterialInstanceDynamic*> NightMats;   // have a "Night" parameter
	UPROPERTY() TArray<USpotLightComponent*> Floods;
	bool bHasMaterials = true;
};
