// Starts everything from an empty level: spawns the world manager, the tower pawn and the controller.
#pragma once
#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "ATCGameMode.generated.h"

UCLASS()
class ATCSIM_API AATCGameMode : public AGameModeBase
{
	GENERATED_BODY()
public:
	AATCGameMode();
	virtual void StartPlay() override;
};
