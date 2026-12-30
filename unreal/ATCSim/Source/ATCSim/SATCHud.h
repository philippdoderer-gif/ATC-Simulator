// In-game interface: status panel (time, weather, binoculars, radar), flight strips, radio log, command buttons and input.
#pragma once
#include "CoreMinimal.h"
#include "Widgets/SCompoundWidget.h"

class AATCWorld;
class SScrollBox;
class SVerticalBox;
class SWrapBox;
class SEditableTextBox;
class SATCRadar;

class SATCHud : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SATCHud) {}
		SLATE_ARGUMENT(AATCWorld*, World)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);
	virtual void Tick(const FGeometry& Geo, const double Time, const float Dt) override;

private:
	void RebuildStrips();
	void RebuildLog();
	void RebuildButtons();
	TSharedRef<SWidget> Panel(TSharedRef<SWidget> Content);
	TSharedRef<SWidget> Button(const FText& Text, TFunction<void()> OnClick);

	TWeakObjectPtr<AATCWorld> World;
	TSharedPtr<SVerticalBox> Strips;
	TSharedPtr<SScrollBox> LogBox;
	TSharedPtr<SWrapBox> Buttons;
	TSharedPtr<SEditableTextBox> Input;
	TSharedPtr<SATCRadar> Radar;
	TArray<TSharedPtr<FString>> WeatherOpts;
	int32 SeenStrips = -1, SeenLog = -1;
	FString ButtonsFor;
	float StripTimer = 0.f;
	TArray<FString> StripKeys;
};
