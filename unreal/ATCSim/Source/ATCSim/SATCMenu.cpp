#include "SATCMenu.h"
#include "ATCSettings.h"
#include "ATCUtil.h"
#include "ATCWorld.h"
#include "AtcCore.h"
#include "Styling/CoreStyle.h"
#include "Widgets/Input/SButton.h"
#include "Widgets/Input/SComboBox.h"
#include "Widgets/Input/SEditableTextBox.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

#define LOCTEXT_NAMESPACE "ATCMenu"

static const TCHAR* GPositions[] = {TEXT("tower"), TEXT("ground"), TEXT("both"), TEXT("center"), TEXT("all")};
static const TCHAR* GPositionNames[] = {TEXT("Tower (runways)"), TEXT("Ground (taxiways)"), TEXT("Ground + Tower"), TEXT("Center (radar)"), TEXT("All positions")};

TSharedRef<SWidget> SATCMenu::Row(const FText& Label, TSharedRef<SWidget> Field)
{
	return SNew(SHorizontalBox)
		+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(0, 4, 12, 4)
		[
			SNew(SBox).WidthOverride(150)
			[
				SNew(STextBlock).Text(Label).Font(FCoreStyle::GetDefaultFontStyle("Bold", 12))
			]
		]
		+ SHorizontalBox::Slot().FillWidth(1).Padding(0, 4)
		[
			Field
		];
}

TSharedRef<SWidget> SATCMenu::Combo(TArray<TSharedPtr<FString>>& Options, int32 Initial, TFunction<void(int32)> OnPick)
{
	TArray<TSharedPtr<FString>>* Opts = &Options;
	TSharedPtr<FString> Current = Options.IsValidIndex(Initial) ? Options[Initial] : Options[0];
	TSharedRef<TSharedPtr<FString>> Sel = MakeShared<TSharedPtr<FString>>(Current);
	return SNew(SComboBox<TSharedPtr<FString>>)
		.OptionsSource(Opts)
		.InitiallySelectedItem(Current)
		.OnGenerateWidget_Lambda([](TSharedPtr<FString> S) -> TSharedRef<SWidget>
		{
			return SNew(STextBlock).Text(FText::FromString(*S)).Font(FCoreStyle::GetDefaultFontStyle("Regular", 12));
		})
		.OnSelectionChanged_Lambda([Opts, Sel, OnPick](TSharedPtr<FString> S, ESelectInfo::Type)
		{
			if (!S.IsValid()) return;
			*Sel = S;
			OnPick(Opts->IndexOfByKey(S));
		})
		[
			SNew(STextBlock)
			.Font(FCoreStyle::GetDefaultFontStyle("Regular", 12))
			.Text_Lambda([Sel]() { return Sel->IsValid() ? FText::FromString(**Sel) : FText::GetEmpty(); })
		];
}

void SATCMenu::Construct(const FArguments& InArgs)
{
	World = InArgs._World;
	FATCSettings& S = FATCSettings::Get();

	int32 ApIdx = 0;
	for (int32 i = 0; i < (int32)atc::Airports().size(); ++i)
	{
		const atc::AirportInfo& A = atc::Airports()[i];
		AirportOpts.Add(MakeShared<FString>(FString::Printf(TEXT("%s (%s)"), *AtcToF(A.name), *AtcToF(A.icao))));
		if (S.Airport == AtcToF(A.code)) ApIdx = i;
	}
	int32 PosIdx = 0;
	for (int32 i = 0; i < 5; ++i)
	{
		PositionOpts.Add(MakeShared<FString>(GPositionNames[i]));
		if (S.Position == GPositions[i]) PosIdx = i;
	}
	for (const TCHAR* T : {TEXT("Light"), TEXT("Normal"), TEXT("Busy")}) TrafficOpts.Add(MakeShared<FString>(T));
	for (const TCHAR* T : {TEXT("Epic (strong PC)"), TEXT("High"), TEXT("Laptop (integrated graphics)")}) QualityOpts.Add(MakeShared<FString>(T));
	for (const TCHAR* T : {TEXT("Modelled airport (hand-built, like a flight simulator)"), TEXT("Google photorealistic 3D (photo scan)")}) SceneryOpts.Add(MakeShared<FString>(T));

	ChildSlot
	[
		SNew(SOverlay)
		+ SOverlay::Slot()
		[
			SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush")).BorderBackgroundColor(FLinearColor(0.01f, 0.02f, 0.05f, 0.55f))
		]
		+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Center)
		[
			SNew(SBox).WidthOverride(620)
			[
				SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush")).BorderBackgroundColor(FLinearColor(0.03f, 0.04f, 0.07f, 0.94f)).Padding(28)
				[
					SNew(SVerticalBox)
					+ SVerticalBox::Slot().AutoHeight().HAlign(HAlign_Center).Padding(0, 0, 0, 4)
					[
						SNew(STextBlock).Text(LOCTEXT("Title", "ATC Simulator")).Font(FCoreStyle::GetDefaultFontStyle("Bold", 26))
					]
					+ SVerticalBox::Slot().AutoHeight().HAlign(HAlign_Center).Padding(0, 0, 0, 18)
					[
						SNew(STextBlock).Text(LOCTEXT("Sub", "Unreal Engine 5 - real airports in 3D - simulation only, not for real navigation"))
						.ColorAndOpacity(FLinearColor(0.7f, 0.74f, 0.8f))
					]
					+ SVerticalBox::Slot().AutoHeight()
					[
						Row(LOCTEXT("Airport", "Airport"), Combo(AirportOpts, ApIdx, [](int32 i) { FATCSettings::Get().Airport = AtcToF(atc::Airports()[FMath::Max(i, 0)].code); }))
					]
					+ SVerticalBox::Slot().AutoHeight()
					[
						Row(LOCTEXT("Position", "Position"), Combo(PositionOpts, PosIdx, [](int32 i) { FATCSettings::Get().Position = GPositions[FMath::Clamp(i, 0, 4)]; }))
					]
					+ SVerticalBox::Slot().AutoHeight()
					[
						Row(LOCTEXT("Traffic", "Traffic"), Combo(TrafficOpts, S.Traffic, [](int32 i) { FATCSettings::Get().Traffic = FMath::Clamp(i, 0, 2); }))
					]
					+ SVerticalBox::Slot().AutoHeight()
					[
						Row(LOCTEXT("Quality", "Graphics"), Combo(QualityOpts, S.Quality, [](int32 i) { FATCSettings::Get().Quality = FMath::Clamp(i, 0, 2); }))
					]
					+ SVerticalBox::Slot().AutoHeight()
					[
						Row(LOCTEXT("Scenery", "Scenery"), Combo(SceneryOpts, FMath::Clamp(S.Scenery, 0, 1), [](int32 i) { FATCSettings::Get().Scenery = FMath::Clamp(i, 0, 1); }))
					]
					+ SVerticalBox::Slot().AutoHeight()
					[
						Row(LOCTEXT("Token", "Cesium ion token"),
							SNew(SEditableTextBox)
							.IsPassword(true)
							.Text(FText::FromString(S.IonToken))
							.HintText(LOCTEXT("TokenHint", "paste your token from ion.cesium.com"))
							.OnTextChanged_Lambda([](const FText& T) { FATCSettings::Get().IonToken = T.ToString().TrimStartAndEnd(); }))
					]
					+ SVerticalBox::Slot().AutoHeight().Padding(0, 18, 0, 10)
					[
						SNew(SButton)
						.HAlign(HAlign_Center)
						.ContentPadding(FMargin(10, 8))
						.OnClicked_Lambda([this]()
						{
							if (World.IsValid()) World->StartGame();
							return FReply::Handled();
						})
						[
							SNew(STextBlock).Text(LOCTEXT("Start", "Start")).Font(FCoreStyle::GetDefaultFontStyle("Bold", 16))
						]
					]
					+ SVerticalBox::Slot().AutoHeight()
					[
						SNew(STextBlock).AutoWrapText(true).ColorAndOpacity(FLinearColor(0.68f, 0.72f, 0.78f))
						.Text(LOCTEXT("Help",
							"Select a flight strip, then use the buttons or type a call, e.g. \"Lufthansa 456 cleared to land runway 26 right\", "
							"\"DLH123 heading 250 descend 5000\".\n"
							"Drag with the left mouse button to look around, mouse wheel to zoom, click an aircraft to select it.\n"
							"Modelled scenery: the airport is built from OpenStreetMap data; with a Cesium ion token (free: ion.cesium.com -> Access Tokens) "
							"the surroundings show real terrain with aerial imagery. Google photorealistic 3D also needs the token."))
					]
					+ SVerticalBox::Slot().AutoHeight().Padding(0, 10, 0, 0)
					[
						SNew(STextBlock).ColorAndOpacity(FLinearColor(0.5f, 0.54f, 0.6f)).Font(FCoreStyle::GetDefaultFontStyle("Regular", 9))
						.Text(LOCTEXT("Credits", "Airport layout (c) OpenStreetMap contributors (ODbL). Terrain and imagery via Cesium ion (Bing Maps); 3D imagery (c) Google."))
					]
				]
			]
		]
	];
}

#undef LOCTEXT_NAMESPACE
