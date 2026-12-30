// Controller's eye in the real tower cab: drag to look around, wheel to zoom (binoculars), click an aircraft to select it.
#pragma once
#include "CoreMinimal.h"
#include "GameFramework/Pawn.h"
#include "ATCTowerPawn.generated.h"

class UCameraComponent;

UCLASS()
class ATCSIM_API AATCTowerPawn : public APawn
{
	GENERATED_BODY()
public:
	AATCTowerPawn();
	virtual void Tick(float DeltaSeconds) override;
	virtual void SetupPlayerInputComponent(UInputComponent* Input) override;

private:
	void ZoomIn();
	void ZoomOut();
	void LookPressed();
	void LookReleased();
	void KeyRadar();
	void KeyTrack();

	UPROPERTY() UCameraComponent* Camera = nullptr;
	double Yaw = 0.0;      // compass degrees
	double Pitch = -4.0;   // degrees, negative looks down
	float Fov = 70.f;
	float TargetFov = 70.f;
	bool bAimed = false;
	bool bLooking = false;
	float DragDistance = 0.f;
	FVector2D PressPos = FVector2D::ZeroVector;
	FVector2D LastMouse = FVector2D::ZeroVector;
};
