#include "ATCAirport.h"
#include "AirportMesh.h"

#include "Components/InstancedStaticMeshComponent.h"
#include "Components/SpotLightComponent.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Materials/MaterialInterface.h"
#include "ProceduralMeshComponent.h"

namespace
{
struct FKindInfo
{
	const TCHAR* Material;
	FLinearColor Fallback;
	bool bNight;      // material has a "Night" parameter
	bool bShadow;
};

// one entry per atc::MeshKind, same order
const FKindInfo GKinds[atc::MK_Count] = {
	{TEXT("MI_ATC_Grass"), FLinearColor(0.10f, 0.17f, 0.06f), false, false},
	{TEXT("MI_ATC_Concrete"), FLinearColor(0.42f, 0.42f, 0.40f), false, false},
	{TEXT("MI_ATC_Asphalt"), FLinearColor(0.07f, 0.07f, 0.075f), false, false},
	{TEXT("MI_ATC_Runway"), FLinearColor(0.05f, 0.05f, 0.055f), false, false},
	{TEXT("MI_ATC_PaintWhite"), FLinearColor(0.8f, 0.8f, 0.78f), false, false},
	{TEXT("MI_ATC_PaintYellow"), FLinearColor(0.8f, 0.45f, 0.02f), false, false},
	{TEXT("M_ATC_Facade"), FLinearColor(0.55f, 0.56f, 0.57f), true, true},
	{TEXT("M_ATC_Roof"), FLinearColor(0.3f, 0.3f, 0.31f), false, true},
	{TEXT("M_ATC_Detail"), FLinearColor(0.5f, 0.52f, 0.54f), false, true},
	{TEXT("M_ATC_Glass"), FLinearColor(0.1f, 0.15f, 0.2f), true, true},
	{TEXT("M_ATC_Detail"), FLinearColor(0.8f, 0.8f, 0.78f), false, true},
	{TEXT("M_ATC_TowerGlass"), FLinearColor(0.05f, 0.08f, 0.1f), false, false},
	{TEXT("M_ATC_Detail"), FLinearColor(0.4f, 0.42f, 0.44f), false, true},
	{TEXT("M_ATC_Glow"), FLinearColor(0.2f, 0.2f, 0.2f), true, true},
};
}

AATCAirport::AATCAirport()
{
	PrimaryActorTick.bCanEverTick = false;
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Root"));
	Mesh = CreateDefaultSubobject<UProceduralMeshComponent>(TEXT("Airport"));
	Mesh->SetupAttachment(RootComponent);
	Mesh->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Mesh->bUseAsyncCooking = true;
	Lamps = CreateDefaultSubobject<UInstancedStaticMeshComponent>(TEXT("Lamps"));
	Lamps->SetupAttachment(RootComponent);
	Lamps->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Lamps->SetCastShadow(false);
	Lamps->NumCustomDataFloats = 3;
	Cars = CreateDefaultSubobject<UInstancedStaticMeshComponent>(TEXT("Cars"));
	Cars->SetupAttachment(RootComponent);
	Cars->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Cars->NumCustomDataFloats = 3;
}

UMaterialInterface* AATCAirport::Mat(const TCHAR* Name, const FLinearColor& Fallback, bool bDynamic)
{
	const FString Path = FString::Printf(TEXT("/Game/ATC/Materials/%s.%s"), Name, Name);
	UMaterialInterface* M = LoadObject<UMaterialInterface>(nullptr, *Path);
	if (!M)
	{
		bHasMaterials = false;
		UMaterialInterface* Basic = LoadObject<UMaterialInterface>(nullptr, TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
		UMaterialInstanceDynamic* D = UMaterialInstanceDynamic::Create(Basic, this);
		if (D) D->SetVectorParameterValue(TEXT("Color"), Fallback);
		return D;
	}
	if (!bDynamic) return M;
	UMaterialInstanceDynamic* D = UMaterialInstanceDynamic::Create(M, this);
	NightMats.Add(D);
	return D;
}

void AATCAirport::Build(const atc::AirportScene& S, const FVector& E, const FVector& N, const FVector& U)
{
	// the map frame is right-handed, Unreal's is left-handed: mirrored triangles must be wound the other way
	const bool bMirror = FVector::DotProduct(FVector::CrossProduct(E, N), U) < 0.0;
	auto ToWorld = [&](double X, double Y, double Z) { return (E * X + N * Y + U * Z) * 100.0; };
	auto Dir = [&](double X, double Y, double Z) { return (E * X + N * Y + U * Z).GetSafeNormal(); };

	TMap<FString, UMaterialInterface*> Shared;
	for (int32 K = 0; K < atc::MK_Count; ++K)
	{
		const atc::MeshBuf& B = S.mesh[K];
		const int32 NV = (int32)B.Verts();
		if (NV == 0 || B.I.empty()) continue;
		TArray<FVector> Pos; Pos.SetNumUninitialized(NV);
		TArray<FVector> Nrm; Nrm.SetNumUninitialized(NV);
		TArray<FVector2D> UV0; UV0.SetNumUninitialized(NV);
		TArray<FVector2D> UV1; UV1.SetNumUninitialized(NV);
		TArray<FColor> Col; Col.SetNumUninitialized(NV);
		TArray<FProcMeshTangent> Tan; Tan.SetNumUninitialized(NV);
		for (int32 i = 0; i < NV; ++i)
		{
			const float* P = &B.P[i * 3];
			const float* Nn = &B.N[i * 3];
			Pos[i] = ToWorld(P[0], P[1], P[2]);
			Nrm[i] = Dir(Nn[0], Nn[1], Nn[2]);
			UV0[i] = FVector2D(B.U0[i * 2], B.U0[i * 2 + 1]);
			UV1[i] = FVector2D(B.U2[i * 2], B.U2[i * 2 + 1]);
			const float* C = &B.C[i * 4];
			// colours are sRGB values; the materials decode them
			Col[i] = FColor((uint8)FMath::Clamp(FMath::RoundToInt(C[0] * 255.f), 0, 255), (uint8)FMath::Clamp(FMath::RoundToInt(C[1] * 255.f), 0, 255),
				(uint8)FMath::Clamp(FMath::RoundToInt(C[2] * 255.f), 0, 255), (uint8)FMath::Clamp(FMath::RoundToInt(C[3] * 255.f), 0, 255));
			const double H = FMath::Sqrt(Nn[0] * Nn[0] + Nn[1] * Nn[1]);
			const FVector T = H < 0.05 ? Dir(1, 0, 0) : Dir(-Nn[1] / H, Nn[0] / H, 0);
			Tan[i] = FProcMeshTangent(T, bMirror);
		}
		TArray<int32> Idx; Idx.SetNumUninitialized((int32)B.I.size());
		for (int32 t = 0; t + 2 < Idx.Num(); t += 3)
		{
			Idx[t] = (int32)B.I[t];
			Idx[t + 1] = (int32)B.I[bMirror ? t + 2 : t + 1];
			Idx[t + 2] = (int32)B.I[bMirror ? t + 1 : t + 2];
		}
		Mesh->CreateMeshSection(K, Pos, Idx, Nrm, UV0, UV1, TArray<FVector2D>(), TArray<FVector2D>(), Col, Tan, false);
		const FKindInfo& Info = GKinds[K];
		if (K == atc::MK_TowerGlass)
		{
			// the controller sits inside the cab: clear glass, or no glass at all if the material is missing
			UMaterialInterface* G = LoadObject<UMaterialInterface>(nullptr, TEXT("/Game/ATC/Materials/M_ATC_TowerGlass.M_ATC_TowerGlass"));
			if (G) Mesh->SetMaterial(K, G);
			else Mesh->SetMeshSectionVisible(K, false);
			continue;
		}
		UMaterialInterface* M = nullptr;
		if (Info.bNight) M = Mat(Info.Material, Info.Fallback, true);
		else
		{
			const FString Key = FString(Info.Material) + (bHasMaterials ? TEXT("") : FString::FromInt(K));
			if (UMaterialInterface** Found = Shared.Find(Key)) M = *Found;
			else { M = Mat(Info.Material, Info.Fallback); Shared.Add(Key, M); }
		}
		Mesh->SetMaterial(K, M);
	}
	Mesh->SetCastShadow(true);

	// runway, approach and taxiway lights
	Lamps->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Sphere.Sphere")));
	Lamps->SetMaterial(0, Mat(TEXT("M_ATC_Lamp"), FLinearColor(1, 1, 0.8f), true));
	{
		TArray<FTransform> Xf;
		Xf.Reserve((int32)S.lamps.size());
		for (const atc::Lamp& L : S.lamps) Xf.Add(FTransform(FRotator::ZeroRotator, ToWorld(L.x, L.y, L.z), FVector(0.55)));
		Lamps->AddInstances(Xf, false, false);
		for (int32 i = 0; i < (int32)S.lamps.size(); ++i)
		{
			const atc::Lamp& L = S.lamps[(size_t)i];
			const float D[3] = {L.r, L.g, L.b};
			Lamps->SetCustomData(i, TArrayView<const float>(D, 3), false);
		}
		Lamps->MarkRenderStateDirty();
	}
	// cars on the car park decks
	Cars->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube")));
	Cars->SetMaterial(0, Mat(TEXT("M_ATC_Instanced"), FLinearColor(0.4f, 0.4f, 0.42f)));
	{
		TArray<FTransform> Xf;
		Xf.Reserve((int32)S.cars.size());
		for (const atc::CarInst& C : S.cars)
		{
			const FVector Fwd = Dir(FMath::Cos(C.yaw), FMath::Sin(C.yaw), 0);
			Xf.Add(FTransform(FRotationMatrix::MakeFromXZ(Fwd, U).Rotator(), ToWorld(C.x, C.y, C.z + 0.7), FVector(4.4, 1.8, 1.4)));
		}
		Cars->AddInstances(Xf, false, false);
		for (int32 i = 0; i < (int32)S.cars.size(); ++i)
		{
			const atc::CarInst& C = S.cars[(size_t)i];
			const float D[3] = {C.r, C.g, C.b};
			Cars->SetCustomData(i, TArrayView<const float>(D, 3), false);
		}
		Cars->MarkRenderStateDirty();
	}
	// apron floodlights (switched on at night)
	for (const atc::Flood& F : S.floods)
	{
		USpotLightComponent* L = NewObject<USpotLightComponent>(this);
		L->SetupAttachment(RootComponent);
		L->RegisterComponent();
		L->SetRelativeLocation(ToWorld(F.x, F.y, F.z - 0.5));
		L->SetWorldRotation(FRotationMatrix::MakeFromX(-U).Rotator());
		L->SetIntensityUnits(ELightUnits::Candelas);
		L->SetIntensity(0.f);
		L->SetAttenuationRadius(16000.f);
		L->SetOuterConeAngle(62.f);
		L->SetInnerConeAngle(35.f);
		L->SetLightColor(FLinearColor(1.f, 0.86f, 0.68f));
		L->SetCastShadows(false);
		L->SetVisibility(false);
		Floods.Add(L);
	}
}

void AATCAirport::SetNight(float Night)
{
	for (UMaterialInstanceDynamic* M : NightMats)
		if (M) M->SetScalarParameterValue(TEXT("Night"), Night);
	for (USpotLightComponent* L : Floods)
	{
		if (!L) continue;
		L->SetVisibility(Night > 0.05f);
		L->SetIntensity(30000.f * Night);
	}
}
