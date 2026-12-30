// Radar scope: range rings, extended centrelines with NM ticks, fixes, targets with trails and data blocks.
// Click a target to select it, mouse wheel to zoom, drag with the right button to pan.
#pragma once
#include "CoreMinimal.h"
#include "Widgets/SLeafWidget.h"

class AATCWorld;

class SATCRadar : public SLeafWidget
{
public:
	SLATE_BEGIN_ARGS(SATCRadar) {}
		SLATE_ARGUMENT(AATCWorld*, World)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);
	virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& Geo, const FSlateRect& Cull, FSlateWindowElementList& Out,
		int32 LayerId, const FWidgetStyle& Style, bool bParentEnabled) const override;
	virtual FVector2D ComputeDesiredSize(float) const override { return FVector2D(600, 600); }
	virtual FReply OnMouseButtonDown(const FGeometry& Geo, const FPointerEvent& E) override;
	virtual FReply OnMouseButtonUp(const FGeometry& Geo, const FPointerEvent& E) override;
	virtual FReply OnMouseMove(const FGeometry& Geo, const FPointerEvent& E) override;
	virtual FReply OnMouseWheel(const FGeometry& Geo, const FPointerEvent& E) override;

private:
	FVector2D ToScreen(const FVector2D& Size, double X, double Y) const;
	TWeakObjectPtr<AATCWorld> World;
	double Scale = 0.006;        // pixels per metre
	FVector2D Pan = FVector2D::ZeroVector;
	bool bPanning = false;
};
