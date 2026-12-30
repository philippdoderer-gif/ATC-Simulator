// Main menu: airport, position, traffic, graphics quality and the Cesium ion token for the real 3D airport.
#pragma once
#include "CoreMinimal.h"
#include "Widgets/SCompoundWidget.h"

class AATCWorld;

class SATCMenu : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SATCMenu) {}
		SLATE_ARGUMENT(AATCWorld*, World)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);

private:
	TSharedRef<SWidget> Row(const FText& Label, TSharedRef<SWidget> Field);
	TSharedRef<SWidget> Combo(TArray<TSharedPtr<FString>>& Options, int32 Initial, TFunction<void(int32)> OnPick);

	TWeakObjectPtr<AATCWorld> World;
	TArray<TSharedPtr<FString>> AirportOpts, PositionOpts, TrafficOpts, QualityOpts, SceneryOpts;
};
