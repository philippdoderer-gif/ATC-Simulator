#include "ATCAircraft.h"
#include "Components/StaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/SpotLightComponent.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInstanceDynamic.h"

static UStaticMesh* ShapeMesh(const TCHAR* Name)
{
	return LoadObject<UStaticMesh>(nullptr, *FString::Printf(TEXT("/Engine/BasicShapes/%s.%s"), Name, Name));
}

static UMaterialInstanceDynamic* Paint(UObject* Outer, const FLinearColor& C)
{
	UMaterialInterface* Base = LoadObject<UMaterialInterface>(nullptr, TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
	UMaterialInstanceDynamic* M = UMaterialInstanceDynamic::Create(Base, Outer);
	if (M) M->SetVectorParameterValue(TEXT("Color"), C);
	return M;
}

AATCAircraft::AATCAircraft()
{
	PrimaryActorTick.bCanEverTick = true;
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Root"));
	RootComponent->SetMobility(EComponentMobility::Movable);
}

UStaticMeshComponent* AATCAircraft::Part(const TCHAR* Shape, const FVector& Pos, const FRotator& Rot, const FVector& Size, UMaterialInstanceDynamic* Mat)
{
	UStaticMeshComponent* C = NewObject<UStaticMeshComponent>(this);
	C->SetStaticMesh(ShapeMesh(Shape));
	C->SetupAttachment(Body);
	C->SetRelativeLocation(Pos * 100.f);   // metres -> cm
	C->SetRelativeRotation(Rot);
	C->SetRelativeScale3D(Size);           // basic shapes are 1 m
	C->SetMaterial(0, Mat);
	C->SetCollisionObjectType(ECC_WorldDynamic);
	C->SetCollisionEnabled(ECollisionEnabled::QueryOnly);
	C->SetCollisionResponseToAllChannels(ECR_Ignore);
	C->SetCollisionResponseToChannel(ECC_Visibility, ECR_Block);
	C->RegisterComponent();
	return C;
}

UPointLightComponent* AATCAircraft::Lamp(const FVector& Pos, const FLinearColor& Col, float Intensity, float Radius)
{
	UPointLightComponent* L = NewObject<UPointLightComponent>(this);
	L->SetupAttachment(Body);
	L->SetRelativeLocation(Pos * 100.f);
	L->SetIntensityUnits(ELightUnits::Candelas);
	L->SetLightColor(Col);
	L->SetIntensity(Intensity);
	L->SetAttenuationRadius(Radius * 100.f);
	L->SetSourceRadius(20.f);
	L->SetCastShadows(false);
	L->RegisterComponent();
	return L;
}

void AATCAircraft::Setup(const FLinearColor& Tail, bool bWide)
{
	Body = NewObject<USceneComponent>(this, TEXT("Body"));
	Body->SetupAttachment(RootComponent);
	Body->RegisterComponent();

	const float L = bWide ? 63.f : 37.6f;     // length
	const float D = bWide ? 5.9f : 3.95f;     // fuselage diameter
	const float S = bWide ? 60.f : 34.f;      // wing span
	const float GH = bWide ? 2.4f : 1.7f;     // gear height (fuselage bottom above ground)
	const float Z = GH + D * 0.5f;            // fuselage axis height

	UMaterialInstanceDynamic* White = Paint(this, FLinearColor(0.85f, 0.86f, 0.88f));
	UMaterialInstanceDynamic* Grey = Paint(this, FLinearColor(0.45f, 0.46f, 0.48f));
	UMaterialInstanceDynamic* Dark = Paint(this, FLinearColor(0.03f, 0.03f, 0.035f));
	UMaterialInstanceDynamic* TailM = Paint(this, Tail);

	// fuselage: a cylinder along X with rounded nose and tapering tail cone
	Part(TEXT("Cylinder"), FVector(0, 0, Z), FRotator(90, 0, 0), FVector(D, D, L * 0.72f), White);
	Part(TEXT("Sphere"), FVector(L * 0.36f, 0, Z - D * 0.04f), FRotator::ZeroRotator, FVector(D * 1.9f, D, D * 0.96f), White);
	Part(TEXT("Sphere"), FVector(-L * 0.36f, 0, Z + D * 0.12f), FRotator(4, 0, 0), FVector(L * 0.30f, D * 0.8f, D * 0.72f), White);
	// cockpit windows
	Part(TEXT("Cube"), FVector(L * 0.415f, 0, Z + D * 0.22f), FRotator(-18, 0, 0), FVector(0.9f, D * 0.55f, 0.35f), Dark);
	// belly / wing box fairing
	Part(TEXT("Sphere"), FVector(-L * 0.02f, 0, Z - D * 0.38f), FRotator::ZeroRotator, FVector(L * 0.24f, D * 0.8f, D * 0.45f), Grey);

	// wings, swept 25 degrees, slight dihedral
	const float Chord = bWide ? 9.f : 5.2f;
	for (int32 Side = -1; Side <= 1; Side += 2)
	{
		const float Half = S * 0.5f;
		const float Sweep = 25.f * Side;
		const FVector Mid = FVector(-Half * 0.5f * FMath::Sin(FMath::DegreesToRadians(25.f)), Side * Half * 0.5f, Z - D * 0.3f + Half * 0.04f);
		Part(TEXT("Cube"), Mid, FRotator(0, Sweep, Side * -4.f), FVector(Chord, Half, 0.38f), White);
		// winglet
		Part(TEXT("Cube"), FVector(Mid.X * 2.f - 1.f, Side * Half, Z - D * 0.3f + Half * 0.08f + 1.f), FRotator(0, Sweep, 0), FVector(1.6f, 0.15f, 2.2f), TailM);
		// engine under the wing
		const float EX = bWide ? 0.33f : 0.34f;
		const float ED = bWide ? 3.4f : 2.1f;
		const FVector EP(L * 0.08f, Side * S * EX * 0.5f * (bWide ? 1.0f : 0.9f), Z - D * 0.3f - ED * 0.7f);
		Part(TEXT("Cylinder"), EP, FRotator(90, 0, 0), FVector(ED, ED, ED * 1.7f), Grey);
		Part(TEXT("Cylinder"), EP + FVector(ED * 0.86f, 0, 0), FRotator(90, 0, 0), FVector(ED * 0.86f, ED * 0.86f, 0.05f), Dark);
		// horizontal stabiliser
		const float HS = S * 0.17f;
		Part(TEXT("Cube"), FVector(-L * 0.44f - HS * 0.2f, Side * HS * 0.5f, Z + D * 0.2f), FRotator(0, Sweep * 1.2f, 0), FVector(Chord * 0.55f, HS, 0.25f), White);
		// main gear
		Gear.Add(Part(TEXT("Cylinder"), FVector(-L * 0.04f, Side * D * 0.75f, GH * 0.5f), FRotator(0, 0, 90), FVector(1.1f, 1.1f, 0.6f), Dark));
		Gear.Add(Part(TEXT("Cylinder"), FVector(-L * 0.04f, Side * D * 0.75f, GH * 0.75f), FRotator::ZeroRotator, FVector(0.25f, 0.25f, GH * 0.6f), Grey));
	}
	// nose gear
	Gear.Add(Part(TEXT("Cylinder"), FVector(L * 0.36f, 0, 0.45f), FRotator(0, 0, 90), FVector(0.8f, 0.8f, 0.4f), Dark));
	Gear.Add(Part(TEXT("Cylinder"), FVector(L * 0.36f, 0, GH * 0.65f), FRotator::ZeroRotator, FVector(0.2f, 0.2f, GH * 0.8f), Grey));
	// fin in airline colour
	const float FH = bWide ? 11.f : 7.5f;
	Part(TEXT("Cube"), FVector(-L * 0.41f, 0, Z + D * 0.45f + FH * 0.5f), FRotator(28, 0, 0), FVector(Chord * 0.9f, 0.35f, FH), TailM);

	// lights: beacons (red, top/bottom), nav (red left, green right), strobes (white), landing light
	Beacons.Add(Lamp(FVector(0, 0, Z + D * 0.52f), FLinearColor(1, 0.05f, 0.02f), 0.f, 25.f));
	Beacons.Add(Lamp(FVector(0, 0, Z - D * 0.52f), FLinearColor(1, 0.05f, 0.02f), 0.f, 25.f));
	NavLights.Add(Lamp(FVector(-S * 0.21f, -S * 0.5f, Z - D * 0.3f), FLinearColor(1, 0.05f, 0.03f), 0.f, 12.f));
	NavLights.Add(Lamp(FVector(-S * 0.21f, S * 0.5f, Z - D * 0.3f), FLinearColor(0.1f, 1, 0.2f), 0.f, 12.f));
	Strobes.Add(Lamp(FVector(-S * 0.22f, -S * 0.5f, Z - D * 0.3f), FLinearColor::White, 0.f, 40.f));
	Strobes.Add(Lamp(FVector(-S * 0.22f, S * 0.5f, Z - D * 0.3f), FLinearColor::White, 0.f, 40.f));
	Strobes.Add(Lamp(FVector(-L * 0.5f, 0, Z + D * 0.2f), FLinearColor::White, 0.f, 30.f));
	Landing = NewObject<USpotLightComponent>(this);
	Landing->SetupAttachment(Body);
	Landing->SetRelativeLocation(FVector(L * 0.3f, 0, GH * 0.8f) * 100.f);
	Landing->SetRelativeRotation(FRotator(-3, 0, 0));
	Landing->SetIntensityUnits(ELightUnits::Candelas);
	Landing->SetLightColor(FLinearColor(1.f, 0.95f, 0.85f));
	Landing->SetIntensity(0.f);
	Landing->SetAttenuationRadius(60000.f);
	Landing->SetOuterConeAngle(14.f);
	Landing->SetInnerConeAngle(6.f);
	Landing->SetCastShadows(false);
	Landing->RegisterComponent();
}

void AATCAircraft::SetGear(bool bDown)
{
	if (bDown == bGearDown) return;
	bGearDown = bDown;
	for (UStaticMeshComponent* G : Gear) if (G) G->SetVisibility(bDown);
}

void AATCAircraft::SetLandingLights(bool bOn)
{
	bLandingLights = bOn;
}

void AATCAircraft::SetPitch(float Degrees)
{
	// rotate about the main gear (about 4 % of the length behind the centre)
	if (Body) Body->SetRelativeRotation(FRotator(Degrees, 0.f, 0.f));
}

void AATCAircraft::SetNight(float Night)
{
	NightK = Night;
}

void AATCAircraft::Tick(float Dt)
{
	Super::Tick(Dt);
	Clock += Dt;
	// lights are always on in reality; their brightness only matters when it is dark
	const float K = FMath::Lerp(0.15f, 1.f, NightK);
	const bool BeaconOn = FMath::Fmod(Clock, 1.2f) < 0.12f;
	const bool StrobeOn = FMath::Fmod(Clock + 0.4f, 1.3f) < 0.06f;
	for (UPointLightComponent* B : Beacons) if (B) B->SetIntensity(BeaconOn ? 600.f * K : 0.f);
	for (UPointLightComponent* N : NavLights) if (N) N->SetIntensity(60.f * K);
	for (UPointLightComponent* S : Strobes) if (S) S->SetIntensity(StrobeOn ? 4000.f * K : 0.f);
	if (Landing) Landing->SetIntensity(bLandingLights ? 150000.f * K : 0.f);
}
