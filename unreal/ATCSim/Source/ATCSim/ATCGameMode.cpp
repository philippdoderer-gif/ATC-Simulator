#include "ATCGameMode.h"
#include "ATCPlayerController.h"
#include "ATCTowerPawn.h"
#include "ATCWorld.h"
#include "Engine/World.h"

AATCGameMode::AATCGameMode()
{
	DefaultPawnClass = AATCTowerPawn::StaticClass();
	PlayerControllerClass = AATCPlayerController::StaticClass();
}

void AATCGameMode::StartPlay()
{
	if (!AATCWorld::Get(this))
	{
		FActorSpawnParameters P;
		P.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
		GetWorld()->SpawnActor<AATCWorld>(AATCWorld::StaticClass(), FTransform::Identity, P);
	}
	Super::StartPlay();
}
