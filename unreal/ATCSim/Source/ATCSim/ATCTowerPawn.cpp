#include "ATCTowerPawn.h"
#include "ATCAircraft.h"
#include "ATCWorld.h"
#include "Camera/CameraComponent.h"
#include "Components/InputComponent.h"
#include "GameFramework/PlayerController.h"
#include "InputCoreTypes.h"

AATCTowerPawn::AATCTowerPawn()
{
	PrimaryActorTick.bCanEverTick = true;
	Camera = CreateDefaultSubobject<UCameraComponent>(TEXT("Camera"));
	RootComponent = Camera;
	Camera->SetFieldOfView(Fov);
	Camera->bConstrainAspectRatio = false;
	// a little filmic depth: very light, it is a pair of eyes, not a cinema camera
	Camera->PostProcessSettings.bOverride_SceneFringeIntensity = true;
	Camera->PostProcessSettings.SceneFringeIntensity = 0.15f;
	bUseControllerRotationYaw = false;
	bUseControllerRotationPitch = false;
}

void AATCTowerPawn::SetupPlayerInputComponent(UInputComponent* Input)
{
	Super::SetupPlayerInputComponent(Input);
	Input->BindKey(EKeys::MouseScrollUp, IE_Pressed, this, &AATCTowerPawn::ZoomIn);
	Input->BindKey(EKeys::MouseScrollDown, IE_Pressed, this, &AATCTowerPawn::ZoomOut);
	Input->BindKey(EKeys::LeftMouseButton, IE_Pressed, this, &AATCTowerPawn::LookPressed);
	Input->BindKey(EKeys::LeftMouseButton, IE_Released, this, &AATCTowerPawn::LookReleased);
	Input->BindKey(EKeys::RightMouseButton, IE_Pressed, this, &AATCTowerPawn::LookPressed);
	Input->BindKey(EKeys::RightMouseButton, IE_Released, this, &AATCTowerPawn::LookReleased);
	Input->BindKey(EKeys::F2, IE_Pressed, this, &AATCTowerPawn::KeyRadar);
	Input->BindKey(EKeys::B, IE_Pressed, this, &AATCTowerPawn::KeyTrack);
}

void AATCTowerPawn::ZoomIn() { TargetFov = FMath::Max(3.f, TargetFov / 1.25f); }
void AATCTowerPawn::ZoomOut() { TargetFov = FMath::Min(90.f, TargetFov * 1.25f); }

void AATCTowerPawn::KeyRadar()
{
	if (AATCWorld* W = AATCWorld::Get(this)) W->bRadar = !W->bRadar;
}

void AATCTowerPawn::KeyTrack()
{
	if (AATCWorld* W = AATCWorld::Get(this)) W->bTrack = !W->bTrack;
}

void AATCTowerPawn::LookPressed()
{
	APlayerController* PC = Cast<APlayerController>(GetController());
	if (!PC) return;
	bLooking = true;
	DragDistance = 0.f;
	float X = 0, Y = 0;
	PC->GetMousePosition(X, Y);
	PressPos = FVector2D(X, Y);
	LastMouse = PressPos;
}

void AATCTowerPawn::LookReleased()
{
	if (!bLooking) return;
	bLooking = false;
	if (DragDistance > 6.f) return;
	// a click without dragging selects the aircraft under the cursor
	APlayerController* PC = Cast<APlayerController>(GetController());
	AATCWorld* W = AATCWorld::Get(this);
	if (!PC || !W) return;
	FVector Origin, Dir;
	if (PC->DeprojectScreenPositionToWorld(PressPos.X, PressPos.Y, Origin, Dir))
	{
		const FString Cs = W->PickAt(Origin, Dir);
		if (!Cs.IsEmpty()) W->Select(Cs);
	}
}

void AATCTowerPawn::Tick(float Dt)
{
	Super::Tick(Dt);
	AATCWorld* W = AATCWorld::Get(this);
	APlayerController* PC = Cast<APlayerController>(GetController());
	if (!W || !W->IsRunning()) return;

	if (!bAimed)
	{
		// start looking at the threshold of the first arrival runway
		bAimed = true;
		const atc::Sim& S = W->Sim;
		if (S.ap && !S.ap->arr.empty() && S.RW.count(S.ap->arr[0]))
		{
			const atc::Runway& R = S.RW.at(S.ap->arr[0]);
			const double Dx = R.x + R.ux * 400.0 - S.ap->towerX, Dy = R.y + R.uy * 400.0 - S.ap->towerY;
			Yaw = FMath::RadiansToDegrees(FMath::Atan2(Dx, Dy));
			Pitch = -FMath::RadiansToDegrees(FMath::Atan2(S.ap->eye, FMath::Sqrt(Dx * Dx + Dy * Dy))) - 1.0;
		}
	}

	if (bLooking && PC)
	{
		// cursor-position delta: works with the cursor visible and the HUD on screen
		float Mx = 0, My = 0;
		PC->GetMousePosition(Mx, My);
		const float Dx = Mx - LastMouse.X, Dy = My - LastMouse.Y;
		LastMouse = FVector2D(Mx, My);
		DragDistance += FMath::Abs(Dx) + FMath::Abs(Dy);
		if (DragDistance > 6.f)
		{
			// drag the view; slower when zoomed in
			const double K = 0.6 * Fov / 70.0;
			Yaw = FMath::Fmod(Yaw - Dx * K * 0.25 + 360.0, 360.0);
			Pitch = FMath::Clamp(Pitch + Dy * K * 0.25, -75.0, 60.0);
			W->bTrack = false;
		}
	}

	if (W->bTrack)
	{
		if (AATCAircraft* A = W->SelectedActor())
		{
			const FVector Eye = W->TowerEye();
			const FVector D = A->GetActorLocation() + W->Up() * 300.0 - Eye;
			const double E = FVector::DotProduct(D, W->East()), N = FVector::DotProduct(D, W->North()), U = FVector::DotProduct(D, W->Up());
			const double DesiredYaw = FMath::RadiansToDegrees(FMath::Atan2(E, N));
			const double DesiredPitch = FMath::RadiansToDegrees(FMath::Atan2(U, FMath::Sqrt(E * E + N * N)));
			const double A0 = FMath::Fmod(DesiredYaw - Yaw + 540.0, 360.0) - 180.0;
			const double K = FMath::Min(1.0, Dt * 6.0);
			Yaw = FMath::Fmod(Yaw + A0 * K + 360.0, 360.0);
			Pitch += (DesiredPitch - Pitch) * K;
			// binoculars: keep an aircraft about 60 m wide on screen
			const double Dist = D.Size() / 100.0;
			TargetFov = FMath::Clamp((float)FMath::RadiansToDegrees(2.0 * FMath::Atan(60.0 / Dist)), 2.5f, 60.f);
		}
	}

	Fov = FMath::FInterpTo(Fov, TargetFov, Dt, 8.f);
	Camera->SetFieldOfView(Fov);
	SetActorLocationAndRotation(W->TowerEye(), W->ViewRotation(Yaw, Pitch));
}
