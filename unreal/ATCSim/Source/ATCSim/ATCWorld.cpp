#include "ATCWorld.h"
#include "ATCAircraft.h"
#include "ATCAirport.h"
#include "AirportMesh.h"
#include "Json.h"
#include "ATCSettings.h"
#include "ATCUtil.h"
#include "SATCHud.h"
#include "SATCMenu.h"

#include "Camera/PlayerCameraManager.h"
#include "Cesium3DTileset.h"
#include "CesiumGeoreference.h"
#include "CesiumIonRasterOverlay.h"
#include "Components/DirectionalLightComponent.h"
#include "Components/ExponentialHeightFogComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/SkyAtmosphereComponent.h"
#include "Components/SkyLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Components/VolumetricCloudComponent.h"
#include "Engine/DirectionalLight.h"
#include "Engine/Engine.h"
#include "Engine/ExponentialHeightFog.h"
#include "Engine/GameViewportClient.h"
#include "Engine/PostProcessVolume.h"
#include "Engine/SkyLight.h"
#include "Engine/StaticMesh.h"
#include "Engine/StaticMeshActor.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Widgets/SWeakWidget.h"


// Cesium ion assets: Google Photorealistic 3D Tiles, Cesium World Terrain, Bing Maps aerial imagery
static const int64 GoogleTilesIonAsset = 2275207;
static const int64 WorldTerrainIonAsset = 1;
static const int64 BingAerialIonAsset = 2;

AATCWorld::AATCWorld()
{
	PrimaryActorTick.bCanEverTick = true;
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Root"));
}

AATCWorld* AATCWorld::Get(const UObject* WorldContext)
{
	UWorld* W = WorldContext ? WorldContext->GetWorld() : nullptr;
	if (!W) return nullptr;
	for (TActorIterator<AATCWorld> It(W); It; ++It) return *It;
	return nullptr;
}

void AATCWorld::BeginPlay()
{
	Super::BeginPlay();
	SetupEnvironment();
	ShowMenu();
}

void AATCWorld::EndPlay(const EEndPlayReason::Type Reason)
{
	HideWidgets();
	Super::EndPlay(Reason);
}

// ------------------------------------------------------------------ widgets
void AATCWorld::ShowWidget(TSharedPtr<SWidget> W)
{
	if (!GEngine || !GEngine->GameViewport || !W.IsValid()) return;
	GEngine->GameViewport->AddViewportWidgetContent(W.ToSharedRef(), 10);
	Shown.Add(W);
}

void AATCWorld::HideWidgets()
{
	if (GEngine && GEngine->GameViewport)
		for (TSharedPtr<SWidget>& W : Shown) if (W.IsValid()) GEngine->GameViewport->RemoveViewportWidgetContent(W.ToSharedRef());
	Shown.Reset();
	Hud.Reset();
	Menu.Reset();
}

void AATCWorld::ShowMenu()
{
	HideWidgets();
	bRunning = false;
	Menu = SNew(SATCMenu).World(this);
	ShowWidget(Menu);
	if (APlayerController* PC = UGameplayStatics::GetPlayerController(this, 0))
	{
		PC->bShowMouseCursor = true;
		FInputModeUIOnly Mode;
		Mode.SetWidgetToFocus(Menu);
		PC->SetInputMode(Mode);
	}
}

void AATCWorld::BackToMenu()
{
	// a fresh level keeps things simple: everything is rebuilt from the menu
	UGameplayStatics::OpenLevel(this, FName(*UGameplayStatics::GetCurrentLevelName(this)));
}

// ------------------------------------------------------------------ start
void AATCWorld::StartGame()
{
	FATCSettings& S = FATCSettings::Get();
	S.Save();
	Ap = atc::FindAirport(AtcToS(S.Airport));
	if (!Ap) Ap = &atc::Airports()[0];
	FString Json;
	const FString File = FPaths::ProjectContentDir() / TEXT("Data") / AtcToF(Ap->file);
	if (!FFileHelper::LoadFileToString(Json, *File))
	{
		TilesMessage = FString::Printf(TEXT("Missing airport data: %s"), *File);
		return;
	}
	Sim.OnRadio = [this](const std::string& Cs, const std::string& Msg, const std::string& Ctl)
	{
		AddLog(AtcToF(atc::Sim::Who(Cs, Ctl, Sim)), AtcToF(Msg));
	};
	Sim.OnChanged = [this]() { ++StripSerial; };
	Sim.Load(AtcToS(S.Airport), AtcToS(Json), AtcToS(S.Position), S.Traffic, (unsigned)FDateTime::Now().GetTicks());

	ApplyQuality();
	SetupGeoreference();
	bModelled = S.Scenery == 0;
	if (bModelled)
	{
		SetupModelled(Json);
		SetupTerrain();
	}
	else
	{
		SetupTiles();
	}
	for (const atc::ParkedAircraft& P : Sim.parked)
	{
		AATCAircraft* A = GetWorld()->SpawnActor<AATCAircraft>();
		const atc::AirlineInfo* Al = atc::FindAirline(P.al);
		A->Setup(Al ? FLinearColor(Al->r, Al->g, Al->b) : FLinearColor::Gray, P.wide);
		A->SetLandingLights(false);
		Parked.Add(A);
	}
	bRunning = true;
	ApplyConditions();

	HideWidgets();
	Hud = SNew(SATCHud).World(this);
	ShowWidget(Hud);
	if (APlayerController* PC = UGameplayStatics::GetPlayerController(this, 0))
	{
		PC->bShowMouseCursor = true;
		FInputModeGameAndUI Mode;
		Mode.SetHideCursorDuringCapture(false);
		Mode.SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock);
		PC->SetInputMode(Mode);
	}
	AddLog(TEXT("ATC"), FString::Printf(TEXT("%s %s - %s. Select a strip, then use the buttons or type a call."), *AtcToF(Ap->icao),
		*S.Position, *AtcToF(Ap->name)));
}

// ------------------------------------------------------------------ graphics presets
void AATCWorld::ApplyQuality()
{
	const int32 Q = FATCSettings::Get().Quality;
	TArray<FString> Cmds;
	if (Q == 0)
	{
		Cmds = {TEXT("sg.ViewDistanceQuality 3"), TEXT("sg.ShadowQuality 3"), TEXT("sg.GlobalIlluminationQuality 3"), TEXT("sg.ReflectionQuality 3"),
			TEXT("sg.PostProcessQuality 3"), TEXT("sg.EffectsQuality 3"), TEXT("r.DynamicGlobalIlluminationMethod 1"), TEXT("r.ReflectionMethod 1"),
			TEXT("r.VolumetricFog 1"), TEXT("r.ScreenPercentage 100")};
	}
	else if (Q == 1)
	{
		Cmds = {TEXT("sg.ViewDistanceQuality 2"), TEXT("sg.ShadowQuality 2"), TEXT("sg.GlobalIlluminationQuality 2"), TEXT("sg.ReflectionQuality 2"),
			TEXT("sg.PostProcessQuality 2"), TEXT("sg.EffectsQuality 2"), TEXT("r.DynamicGlobalIlluminationMethod 1"), TEXT("r.ReflectionMethod 1"),
			TEXT("r.VolumetricFog 1"), TEXT("r.ScreenPercentage 85")};
	}
	else
	{
		// laptop / integrated graphics: no Lumen (sky light only), screen-space reflections, rendered at 67 % and upscaled by TSR
		Cmds = {TEXT("sg.ViewDistanceQuality 1"), TEXT("sg.ShadowQuality 1"), TEXT("sg.GlobalIlluminationQuality 1"), TEXT("sg.ReflectionQuality 1"),
			TEXT("sg.PostProcessQuality 1"), TEXT("sg.EffectsQuality 1"), TEXT("r.DynamicGlobalIlluminationMethod 0"), TEXT("r.ReflectionMethod 2"),
			TEXT("r.VolumetricFog 0"), TEXT("r.ScreenPercentage 67"), TEXT("r.VolumetricCloud.SampleMinCount 1"), TEXT("t.MaxFPS 60")};
	}
	for (const FString& C : Cmds) GEngine->Exec(GetWorld(), *C);
}

// ------------------------------------------------------------------ geography
void AATCWorld::SetupGeoreference()
{
	Geo = ACesiumGeoreference::GetDefaultGeoreference(this);
	if (Geo)
	{
		Geo->SetOriginPlacement(EOriginPlacement::CartographicOrigin);
		Geo->SetOriginLongitudeLatitudeHeight(FVector(Ap->originLon, Ap->originLat, Ap->ellipsoidHeight));
		const FVector LLH(Ap->originLon, Ap->originLat, Ap->ellipsoidHeight);
		O = Geo->TransformLongitudeLatitudeHeightPositionToUnreal(LLH);
		E = (Geo->TransformLongitudeLatitudeHeightPositionToUnreal(LLH + FVector(0.001, 0, 0)) - O).GetSafeNormal();
		N = (Geo->TransformLongitudeLatitudeHeightPositionToUnreal(LLH + FVector(0, 0.001, 0)) - O).GetSafeNormal();
		U = (Geo->TransformLongitudeLatitudeHeightPositionToUnreal(LLH + FVector(0, 0, 100.0)) - O).GetSafeNormal();
	}
	else
	{
		// no Cesium: east = +X, north = -Y (Unreal is left-handed), up = +Z
		O = FVector::ZeroVector; E = FVector(1, 0, 0); N = FVector(0, -1, 0); U = FVector(0, 0, 1);
	}
}

void AATCWorld::SetupTiles()
{
	const FATCSettings& S = FATCSettings::Get();
	if (S.IonToken.IsEmpty() && S.GoogleKey.IsEmpty())
	{
		TilesMessage = TEXT("No Cesium ion token: the real airport is not shown. Enter your token in the main menu.");
		SpawnFlatGround();
		bGroundFound = true;
		return;
	}
	Tiles = GetWorld()->SpawnActor<ACesium3DTileset>();
	if (!Tiles) return;
	if (!S.GoogleKey.IsEmpty())
	{
		Tiles->SetTilesetSource(ETilesetSource::FromUrl);
		Tiles->SetUrl(FString::Printf(TEXT("https://tile.googleapis.com/v1/3dtiles/root.json?key=%s"), *S.GoogleKey));
	}
	else
	{
		Tiles->SetTilesetSource(ETilesetSource::FromCesiumIon);
		Tiles->SetIonAssetID(GoogleTilesIonAsset);
		Tiles->SetIonAccessToken(S.IonToken);
	}
	// sharper tiles at high quality (lower error = more detail)
	Tiles->SetMaximumScreenSpaceError(S.Quality == 0 ? 8.0 : (S.Quality == 1 ? 12.0 : 16.0));
	TilesMessage = TEXT("Loading the 3D airport...");
}

void AATCWorld::SpawnFlatGround()
{
	// plain green ground so the simulation still works without terrain
	AStaticMeshActor* G = GetWorld()->SpawnActor<AStaticMeshActor>(MapToWorld(0, 0, -0.25), FRotator::ZeroRotator);
	if (!G) return;
	G->GetStaticMeshComponent()->SetMobility(EComponentMobility::Movable);
	G->GetStaticMeshComponent()->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Plane.Plane")));
	G->GetStaticMeshComponent()->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	G->SetActorRotation(FRotationMatrix::MakeFromXZ(E, U).Rotator());
	G->SetActorScale3D(FVector(30000, 30000, 1));   // 30 km
	UMaterialInstanceDynamic* M = UMaterialInstanceDynamic::Create(LoadObject<UMaterialInterface>(nullptr, TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial")), G);
	if (M) { M->SetVectorParameterValue(TEXT("Color"), FLinearColor(0.09f, 0.15f, 0.05f)); G->GetStaticMeshComponent()->SetMaterial(0, M); }
	FlatGround = G;
}

// ------------------------------------------------------------------ hand-built airport
void AATCWorld::SetupModelled(const FString& LayoutJson)
{
	atc::JVal Layout, Bld;
	if (!atc::ParseJson(AtcToS(LayoutJson), Layout)) return;
	FString BldText;
	FString BldName = AtcToF(Ap->file);
	BldName.RemoveFromEnd(TEXT(".json"));
	const bool bHasBld = FFileHelper::LoadFileToString(BldText, *(FPaths::ProjectContentDir() / TEXT("Data") / (BldName + TEXT("_bld.json"))))
		&& atc::ParseJson(AtcToS(BldText), Bld);
	atc::AirportScene Scene;
	if (!atc::BuildAirport(*Ap, Layout, bHasBld ? &Bld : nullptr, Scene)) return;
	Field = FVector4(Scene.fx0, Scene.fy0, Scene.fx1, Scene.fy1);
	Airport = GetWorld()->SpawnActor<AATCAirport>(MapToWorld(0, 0, 0), FRotator::ZeroRotator);
	if (!Airport) return;
	Airport->Build(Scene, E, N, U);
	if (!Airport->HasMaterials())
		AddLog(TEXT("ATC"), TEXT("Airport materials not found (/Game/ATC/Materials). Restart the editor once so Content/Python/init_unreal.py can create them."));
}

void AATCWorld::SetupTerrain()
{
	const FATCSettings& S = FATCSettings::Get();
	if (S.IonToken.IsEmpty())
	{
		TilesMessage = TEXT("No Cesium ion token: flat ground around the airport. Enter your token in the main menu for real terrain and aerial imagery.");
		SpawnFlatGround();
		bGroundFound = true;
		return;
	}
	Tiles = GetWorld()->SpawnActor<ACesium3DTileset>();
	if (!Tiles) return;
	Tiles->SetTilesetSource(ETilesetSource::FromCesiumIon);
	Tiles->SetIonAssetID(WorldTerrainIonAsset);
	Tiles->SetIonAccessToken(S.IonToken);
	Tiles->SetMaximumScreenSpaceError(S.Quality == 0 ? 2.0 : (S.Quality == 1 ? 4.0 : 8.0));
	UCesiumIonRasterOverlay* Img = NewObject<UCesiumIonRasterOverlay>(Tiles, TEXT("AerialImagery"));
	Img->IonAssetID = BingAerialIonAsset;
	Img->IonAccessToken = S.IonToken;
	Tiles->AddInstanceComponent(Img);
	Img->RegisterComponent();
	TilesMessage = TEXT("Loading terrain...");
}

FVector AATCWorld::MapToWorld(double X, double Y, double H) const
{
	return O + (E * X + N * Y + U * (H + GroundOffset)) * 100.0;
}

FVector2D AATCWorld::WorldToMap(const FVector& P) const
{
	const FVector D = (P - O) / 100.0;
	return FVector2D(FVector::DotProduct(D, E), FVector::DotProduct(D, N));
}

FVector AATCWorld::TowerEye() const
{
	return Ap ? MapToWorld(Ap->towerX, Ap->towerY, Ap->eye) : FVector(0, 0, 7000);
}

FRotator AATCWorld::ViewRotation(double YawDeg, double PitchDeg) const
{
	const double Y = FMath::DegreesToRadians(YawDeg), P = FMath::DegreesToRadians(PitchDeg);
	const FVector Flat = N * FMath::Cos(Y) + E * FMath::Sin(Y);   // compass: 0 = north, 90 = east
	const FVector Dir = Flat * FMath::Cos(P) + U * FMath::Sin(P);
	return FRotationMatrix::MakeFromXZ(Dir, U).Rotator();
}

double AATCWorld::GroundAt(double X, double Y)
{
	if (!Tiles || bModelled) return GroundOffset;
	const FIntPoint Cell(FMath::FloorToInt(X / 20.0), FMath::FloorToInt(Y / 20.0));
	const float Now = GetWorld()->GetTimeSeconds();
	if (const FVector2D* C = GroundCache.Find(Cell))
		if (Now - C->Y < 12.f) return C->X;
	// lowest of five samples: skips aircraft, vehicles and jet bridges baked into the photogrammetry
	FCollisionQueryParams Q(TEXT("ATCGroundAt"), true);
	const FCollisionObjectQueryParams Static(ECC_WorldStatic);
	double Best = 1e9;
	const double Cx = (Cell.X + 0.5) * 20.0, Cy = (Cell.Y + 0.5) * 20.0;
	const double Off[5][2] = {{0, 0}, {28, 0}, {-28, 0}, {0, 28}, {0, -28}};
	for (const auto& D : Off)
	{
		FHitResult Hit;
		const FVector A = MapToWorldAbs(Cx + D[0], Cy + D[1], GroundOffset + 300.0);
		const FVector B = MapToWorldAbs(Cx + D[0], Cy + D[1], GroundOffset - 300.0);
		if (GetWorld()->LineTraceSingleByObjectType(Hit, A, B, Static, Q))
			Best = FMath::Min(Best, FVector::DotProduct(Hit.ImpactPoint - O, U) / 100.0);
	}
	// keep close to the field level: a miss or a wild value falls back to it
	const double H = (Best < 1e8 && FMath::Abs(Best - GroundOffset) < 25.0) ? Best + 0.05 : GroundOffset;
	GroundCache.Add(Cell, FVector2D(H, Now));
	return H;
}

void AATCWorld::CalibrateGround()
{
	if (!Ap) return;
	TArray<double> Hs;
	FCollisionQueryParams Q(TEXT("ATCGround"), true);
	const FCollisionObjectQueryParams Static(ECC_WorldStatic);   // the tiles; aircraft are WorldDynamic
	if (bModelled)
	{
		// terrain under the airfield: the platform goes just above its highest point (clamped against outliers),
		// so the terrain stays hidden under the grass and pavement
		for (int32 j = 0; j <= 6; ++j)
			for (int32 i = 0; i <= 8; ++i)
			{
				const double X = FMath::Lerp(Field.X + 300.0, Field.Z - 300.0, i / 8.0), Y = FMath::Lerp(Field.Y + 300.0, Field.W - 300.0, j / 6.0);
				FHitResult Hit;
				if (GetWorld()->LineTraceSingleByObjectType(Hit, MapToWorldAbs(X, Y, 1500.0), MapToWorldAbs(X, Y, -1500.0), Static, Q))
					Hs.Add(FVector::DotProduct(Hit.ImpactPoint - O, U) / 100.0);
			}
		if (Hs.Num() >= 20)
		{
			Hs.Sort();
			const double Med = Hs[Hs.Num() / 2];
			GroundOffset = FMath::Min(Hs.Last(), Med + 6.0) + 0.3;
			bGroundFound = true;
			bTilesReady = true;
			TilesMessage.Reset();
			if (Airport) Airport->SetActorLocation(MapToWorld(0, 0, 0));
			ApplyConditions();
		}
		else if (++GroundTries > 180 && !bGroundFound)
		{
			bGroundFound = true;
			TilesMessage = TEXT("Could not load the terrain - check your Cesium ion token and internet connection.");
		}
		return;
	}
	// trace down onto the 3D tiles at the runway ends: the median height is the airfield level
	for (auto& KV : Sim.RW)
	{
		const atc::Runway& R = KV.second;
		for (double Along : {300.0, 900.0})
		{
			const double X = R.x + R.ux * Along, Y = R.y + R.uy * Along;
			const FVector A = O + (E * X + N * Y + U * 400.0) * 100.0;
			const FVector B = O + (E * X + N * Y - U * 400.0) * 100.0;
			FHitResult Hit;
			if (GetWorld()->LineTraceSingleByObjectType(Hit, A, B, Static, Q))
				Hs.Add(FVector::DotProduct(Hit.ImpactPoint - O, U) / 100.0);
		}
	}
	if (Hs.Num() >= 3)
	{
		Hs.Sort();
		GroundOffset = Hs[Hs.Num() / 2] + 0.05;
		bGroundFound = true;
		GroundCache.Reset();
		bTilesReady = true;
		TilesMessage.Reset();
		ApplyConditions();
	}
	else if (++GroundTries > 180 && !bGroundFound)
	{
		bGroundFound = true;   // give up and keep the estimate
		TilesMessage = TEXT("Could not find the ground in the 3D tiles - check your Cesium ion token and internet connection.");
	}
}

// ------------------------------------------------------------------ environment
void AATCWorld::SetupEnvironment()
{
	UWorld* W = GetWorld();
	FActorSpawnParameters P;
	P.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;

	W->SpawnActor<ASkyAtmosphere>(FVector::ZeroVector, FRotator::ZeroRotator, P);

	Sun = W->SpawnActorDeferred<ADirectionalLight>(ADirectionalLight::StaticClass(), FTransform::Identity, nullptr, nullptr, ESpawnActorCollisionHandlingMethod::AlwaysSpawn);
	if (Sun)
	{
		Sun->GetLightComponent()->SetMobility(EComponentMobility::Movable);
		Sun->FinishSpawning(FTransform::Identity);
		if (UDirectionalLightComponent* L = Cast<UDirectionalLightComponent>(Sun->GetLightComponent()))
		{
			L->SetAtmosphereSunLight(true);
			L->SetAtmosphereSunLightIndex(0);
			L->ForwardShadingPriority = 1;   // the sun wins over the moon for fog and translucency
			L->SetIntensity(10.f);
			L->SetLightSourceAngle(0.53f);
			L->SetCastShadows(true);
		}
	}
	Moon = W->SpawnActorDeferred<ADirectionalLight>(ADirectionalLight::StaticClass(), FTransform::Identity, nullptr, nullptr, ESpawnActorCollisionHandlingMethod::AlwaysSpawn);
	if (Moon)
	{
		Moon->GetLightComponent()->SetMobility(EComponentMobility::Movable);
		Moon->FinishSpawning(FTransform::Identity);
		if (UDirectionalLightComponent* L = Cast<UDirectionalLightComponent>(Moon->GetLightComponent()))
		{
			L->SetAtmosphereSunLight(true);
			L->SetAtmosphereSunLightIndex(1);
			L->ForwardShadingPriority = 0;
			L->SetIntensity(0.f);
			L->SetLightColor(FLinearColor(0.55f, 0.65f, 0.9f));
			L->SetCastShadows(false);
		}
	}
	SkyLight = W->SpawnActorDeferred<ASkyLight>(ASkyLight::StaticClass(), FTransform::Identity, nullptr, nullptr, ESpawnActorCollisionHandlingMethod::AlwaysSpawn);
	if (SkyLight)
	{
		USkyLightComponent* S = SkyLight->GetLightComponent();
		S->SetMobility(EComponentMobility::Movable);
		S->bRealTimeCapture = true;
		SkyLight->FinishSpawning(FTransform::Identity);
	}
	Fog = W->SpawnActor<AExponentialHeightFog>(FVector::ZeroVector, FRotator::ZeroRotator, P);
	if (Fog)
	{
		UExponentialHeightFogComponent* F = Fog->GetComponent();
		F->SetFogDensity(0.02f);
		F->SetFogHeightFalloff(0.2f);
		F->SetVolumetricFog(true);
	}
	Clouds = W->SpawnActor<AVolumetricCloud>(FVector::ZeroVector, FRotator::ZeroRotator, P);
	if (Clouds)
	{
		if (UVolumetricCloudComponent* C = Clouds->FindComponentByClass<UVolumetricCloudComponent>())
		{
			C->SetLayerBottomAltitude(1.6f);
			C->SetLayerHeight(5.f);
			if (UMaterialInterface* M = LoadObject<UMaterialInterface>(nullptr, TEXT("/Engine/EngineSky/VolumetricClouds/m_SimpleVolumetricCloud_Inst.m_SimpleVolumetricCloud_Inst")))
				C->SetMaterial(M);
		}
	}
	Post = W->SpawnActor<APostProcessVolume>(FVector::ZeroVector, FRotator::ZeroRotator, P);
	if (Post)
	{
		Post->bUnbound = true;
		FPostProcessSettings& S = Post->Settings;
		S.bOverride_MotionBlurAmount = true; S.MotionBlurAmount = 0.f;
		S.bOverride_BloomIntensity = true; S.BloomIntensity = 0.6f;
		S.bOverride_VignetteIntensity = true; S.VignetteIntensity = 0.25f;
		// gentle film grade: a touch more saturation and contrast, cool shadows, warm highlights
		S.bOverride_ColorSaturation = true; S.ColorSaturation = FVector4(1.06, 1.06, 1.06, 1.0);
		S.bOverride_ColorContrast = true; S.ColorContrast = FVector4(1.04, 1.04, 1.04, 1.0);
		S.bOverride_ColorGainShadows = true; S.ColorGainShadows = FVector4(0.98, 1.0, 1.04, 1.0);
		S.bOverride_ColorGainHighlights = true; S.ColorGainHighlights = FVector4(1.03, 1.01, 0.97, 1.0);
		S.bOverride_LensFlareIntensity = true; S.LensFlareIntensity = 0.25f;
	}
	// rain: thin streaks around the camera
	Rain = NewObject<UInstancedStaticMeshComponent>(this, TEXT("Rain"));
	Rain->SetupAttachment(RootComponent);
	Rain->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube")));
	UMaterialInstanceDynamic* RM = UMaterialInstanceDynamic::Create(LoadObject<UMaterialInterface>(nullptr, TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial")), this);
	if (RM) { RM->SetVectorParameterValue(TEXT("Color"), FLinearColor(0.55f, 0.58f, 0.62f)); Rain->SetMaterial(0, RM); }
	Rain->SetCastShadow(false);
	Rain->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	Rain->SetMobility(EComponentMobility::Movable);
	Rain->RegisterComponent();
	Rain->SetVisibility(false);
}

void AATCWorld::ApplyConditions()
{
	if (!Ap) return;
	const FDateTime Utc = FDateTime::UtcNow();
	const int32 Off = atc::UtcOffset(*Ap, Utc.GetMonth(), Utc.GetDay());
	if (bLiveTime) Hour = FMath::Fmod(Utc.GetHour() + Utc.GetMinute() / 60.f + Off + 24.f, 24.f);
	double D[3];
	atc::SunDirection(*Ap, Hour, Off, Utc.GetDayOfYear(), D);
	const FVector SunDir = (E * D[0] + N * D[1] + U * D[2]).GetSafeNormal();
	const float El = (float)FMath::Asin(D[2]);
	Night = 1.f - FMath::SmoothStep(FMath::DegreesToRadians(-7.f), FMath::DegreesToRadians(3.f), El);
	const float Overcast = Weather == 0 || Weather == 1 ? 0.f : (Weather == 2 ? 0.75f : (Weather == 3 ? 0.95f : 1.f));
	if (Sun)
	{
		Sun->SetActorRotation(FRotationMatrix::MakeFromX(-SunDir).Rotator());
		Sun->GetLightComponent()->SetIntensity(10.f * (1.f - Overcast * 0.7f));
	}
	if (Moon)
	{
		// moon roughly opposite the sun
		FVector MoonDir = (-SunDir + U * 0.6f).GetSafeNormal();
		Moon->SetActorRotation(FRotationMatrix::MakeFromX(-MoonDir).Rotator());
		Moon->GetLightComponent()->SetIntensity(0.4f * Night * (1.f - Overcast));
	}
	if (Clouds) Clouds->SetActorHiddenInGame(Weather == 0 || Weather == 4);
	if (Fog)
	{
		const float Dens[5] = {0.01f, 0.015f, 0.03f, 0.08f, 0.6f};
		Fog->GetComponent()->SetFogDensity(Dens[FMath::Clamp(Weather, 0, 4)]);
	}
	if (Post)
	{
		// keep night dark instead of letting auto exposure turn it into grey day
		Post->Settings.bOverride_AutoExposureMinBrightness = true;
		Post->Settings.AutoExposureMinBrightness = FMath::Lerp(-4.f, -1.5f, Night);
		Post->Settings.bOverride_AutoExposureBias = true;
		Post->Settings.AutoExposureBias = -0.3f * Overcast;
	}
	if (Rain) Rain->SetVisibility(Weather == 3);
	for (auto& KV : Actors) if (KV.Value) KV.Value->SetNight(Night);
	for (AATCAircraft* A : Parked) if (A) A->SetNight(Night);
	if (Airport) Airport->SetNight(Night);
}

// ------------------------------------------------------------------ loop
void AATCWorld::Tick(float Dt)
{
	Super::Tick(Dt);
	if (!bRunning) return;
	Dt = FMath::Min(Dt, 0.25f);
	// the tiles keep refining for a while: measure the field level again a few times
	if (bGroundFound && Tiles && Recalibrations < 10)
	{
		RecalTimer += Dt;
		if (RecalTimer > 12.f) { RecalTimer = 0.f; ++Recalibrations; CalibrateGround(); }
	}
	if (!bGroundFound)
	{
		GroundTimer += Dt;
		if (GroundTimer > 1.f) { GroundTimer = 0.f; CalibrateGround(); }
		if (Tiles && !bGroundFound)
		{
			const int32 Pct = FMath::RoundToInt(Tiles->GetLoadProgress());
			TilesMessage = bModelled ? FString::Printf(TEXT("Loading terrain... %d%%"), Pct) : FString::Printf(TEXT("Loading the 3D airport... %d%%"), Pct);
		}
	}
	Sim.Step(Dt);
	SyncAircraft(Dt);
	UpdateRain(Dt);
	ConditionsTimer += Dt;
	if (bLiveTime && ConditionsTimer > 20.f) { ConditionsTimer = 0.f; ApplyConditions(); }
}

void AATCWorld::SyncAircraft(float Dt)
{
	TSet<FString> Seen;
	auto Place = [&](const FString& Cs, const std::string& Al, bool bWide, double X, double Y, double AltM, double HdgMath, double PitchDeg, bool bGear, bool bLights)
	{
		Seen.Add(Cs);
		AATCAircraft** Found = Actors.Find(Cs);
		AATCAircraft* A = Found ? *Found : nullptr;
		if (!A)
		{
			A = GetWorld()->SpawnActor<AATCAircraft>();
			const atc::AirlineInfo* Info = atc::FindAirline(Al);
			A->Setup(Info ? FLinearColor(Info->r, Info->g, Info->b) : FLinearColor::Gray, bWide);
			A->Callsign = Cs;
			A->SetNight(Night);
			Actors.Add(Cs, A);
		}
		const FVector Fwd = E * FMath::Cos(HdgMath) + N * FMath::Sin(HdgMath);
		// on and near the ground follow the real surface, higher up the field level
		double Base = GroundOffset;
		if (AltM < 450.0)
		{
			const double G = GroundAt(X, Y);
			Base = FMath::Lerp(G, GroundOffset, FMath::Clamp((AltM - 150.0) / 300.0, 0.0, 1.0));
		}
		A->SetActorLocationAndRotation(MapToWorldAbs(X, Y, Base + AltM), FRotationMatrix::MakeFromXZ(Fwd, U).Rotator());
		A->SetPitch((float)PitchDeg);
		A->SetGear(bGear);
		A->SetLandingLights(bLights);
	};
	for (auto& F : Sim.P)
		Place(AtcToF(F->cs), F->al, F->wide, F->pos.x, F->pos.y, F->alt, F->hdg, F->pitch, F->gear, F->lights);
	// radar traffic is drawn too while it is within sight of the tower
	for (auto& F : Sim.C)
	{
		if (F->pos.length() > 45000.0) continue;
		const double AltM = F->alt / 3.281;
		const double Pitch = F->ta > F->alt + 100 ? 8.0 : (F->ta < F->alt - 100 ? -2.0 : 1.0);
		Place(AtcToF(F->cs), F->al, F->wide, F->pos.x, F->pos.y, AltM, FMath::DegreesToRadians(90.0 - F->hdg), Pitch, !F->dep && F->alt < 3500.0, F->alt < 10000.0);
	}
	TArray<FString> Gone;
	for (auto& KV : Actors) if (!Seen.Contains(KV.Key)) Gone.Add(KV.Key);
	for (const FString& Cs : Gone)
	{
		if (AATCAircraft* A = Actors[Cs]) A->Destroy();
		Actors.Remove(Cs);
	}
	for (int32 i = 0; i < Parked.Num() && i < (int32)Sim.parked.size(); ++i)
	{
		const atc::ParkedAircraft& P = Sim.parked[i];
		const FVector Fwd = E * FMath::Cos(P.hdg) + N * FMath::Sin(P.hdg);
		Parked[i]->SetActorLocationAndRotation(MapToWorldAbs(P.p.x, P.p.y, GroundAt(P.p.x, P.p.y)), FRotationMatrix::MakeFromXZ(Fwd, U).Rotator());
	}
}

void AATCWorld::UpdateRain(float Dt)
{
	if (!Rain || Weather != 3) return;
	APlayerCameraManager* Cam = UGameplayStatics::GetPlayerCameraManager(this, 0);
	if (!Cam) return;
	const FVector C = Cam->GetCameraLocation();
	const FVector Fwd = Cam->GetCameraRotation().Vector();
	const int32 Count = 1500;
	if (RainDrops.Num() != Count)
	{
		RainDrops.SetNum(Count);
		for (FVector& D : RainDrops) D = FVector(FMath::FRandRange(-6000.f, 6000.f), FMath::FRandRange(-6000.f, 6000.f), FMath::FRandRange(-3000.f, 3000.f));
		Rain->ClearInstances();
		for (int32 i = 0; i < Count; ++i) Rain->AddInstance(FTransform::Identity, true);
	}
	const FVector Center = C + Fwd * 3000.f;
	for (int32 i = 0; i < Count; ++i)
	{
		FVector& D = RainDrops[i];
		D.Z -= 900.f * Dt;   // 9 m/s
		if (D.Z < -3000.f) D.Z += 6000.f;
		const FTransform T(FQuat::FindBetweenNormals(FVector::UpVector, U), Center + E * D.X + N * D.Y + U * D.Z, FVector(0.012f, 0.012f, 0.9f));
		Rain->UpdateInstanceTransform(i, T, true, i == Count - 1, true);
	}
}

// ------------------------------------------------------------------ HUD actions
void AATCWorld::AddLog(const FString& Who, const FString& Text)
{
	Log.Add(TPair<FString, FString>(Who, Text));
	if (Log.Num() > 80) Log.RemoveAt(0, Log.Num() - 80);
	++LogSerial;
}

void AATCWorld::Transmit(const FString& Text)
{
	if (Text.TrimStartAndEnd().IsEmpty() || !bRunning) return;
	AddLog(TEXT("You"), Text);
	const std::string R = Sim.Exec(AtcToS(Text), AtcToS(SelectedCs));
	if (!R.empty()) AddLog(TEXT("ATC"), AtcToF(R));
	++StripSerial;
}

void AATCWorld::QuickCommand(const FString& Cmd)
{
	if (!bRunning) return;
	if (SelectedCs.IsEmpty()) { AddLog(TEXT("ATC"), TEXT("(select a flight strip first)")); return; }
	atc::RFlight* R = Sim.FindRadar(AtcToS(SelectedCs));
	if (R)
	{
		// radar buttons are sent as phrases through the parser
		FString Phrase;
		if (Cmd == TEXT("contact")) Phrase = TEXT("radar contact");
		else if (Cmd == TEXT("dctif")) Phrase = FString::Printf(TEXT("direct IF%s"), *AtcToF(R->rw));
		else if (Cmd == TEXT("ils")) Phrase = TEXT("cleared ILS");
		else if (Cmd == TEXT("tower")) Phrase = TEXT("contact tower");
		else if (Cmd == TEXT("next")) Phrase = TEXT("contact next sector");
		else if (Cmd == TEXT("down")) Phrase = FString::Printf(TEXT("descend %d"), FMath::Max(3000, (int32)(R->ta - 2000)));
		else if (Cmd == TEXT("up")) Phrase = FString::Printf(TEXT("climb %d"), FMath::Min(24000, (int32)(R->ta + 2000)));
		Transmit(SelectedCs + TEXT(" ") + Phrase);
		return;
	}
	AddLog(TEXT("You"), FString::Printf(TEXT("%s %s"), *SelectedCs, *Cmd));
	const std::string Res = Sim.Command(AtcToS(SelectedCs), AtcToS(Cmd));
	if (!Res.empty()) AddLog(TEXT("ATC"), AtcToF(Res));
	++StripSerial;
}

void AATCWorld::Select(const FString& Cs)
{
	SelectedCs = Cs;
	++StripSerial;
}

AATCAircraft* AATCWorld::SelectedActor() const
{
	AATCAircraft* const* A = Actors.Find(SelectedCs);
	return A ? *A : nullptr;
}

FString AATCWorld::PickAt(const FVector& Origin, const FVector& Dir) const
{
	FString Best;
	double BestScore = 1e30;
	for (auto& KV : Actors)
	{
		if (!KV.Value) continue;
		const FVector P = KV.Value->GetActorLocation() + U * 400.0;
		const FVector D = P - Origin;
		const double Along = FVector::DotProduct(D, Dir);
		if (Along < 0) continue;
		const double Off = (D - Dir * Along).Size();
		// accept within ~1.2 degrees or 30 m
		const double Tol = FMath::Max(3000.0, Along * 0.021);
		if (Off < Tol && Off / Tol < BestScore) { BestScore = Off / Tol; Best = KV.Key; }
	}
	return Best;
}

FString AATCWorld::StatusLine() const
{
	return TilesMessage;
}
