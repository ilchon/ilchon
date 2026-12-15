# ilchon_design

Tokens, theme and the shared components that every screen is built from. Features import only this package for look and feel and never import material directly. Components wrap `material_ui` (text input, focus, scrolling stay with it) and read colors, sizes and type from the tokens.

```dart
MaterialApp(theme: IlchonTheme.themeData(locale: const Locale('ko')), home: const Screen());

Scaffold(
  appBar: IlchonAppBar(title: '12단어', onBack: goBack, backLabel: '뒤로'),
  body: Padding(
    padding: const EdgeInsets.all(IlchonSpace.page),
    child: Column(
      children: [
        IlchonCard(child: Text('순서대로 안전한 곳에 적어 두세요')),
        IlchonTextField(label: '12단어', kind: IlchonTextFieldKind.words),
        IlchonTextField(label: 'PIN', kind: IlchonTextFieldKind.pin, maxLength: 6, onChanged: onPin),
        IlchonButton(label: '다음', loading: saving, onPressed: next),
        IlchonButton(label: '12단어로 복구', variant: IlchonButtonVariant.secondary, onPressed: restore),
        IlchonButton(label: '나중에', variant: IlchonButtonVariant.text, onPressed: later),
      ],
    ),
  ),
);

// Use inside DialogPage or IlchonConfirmOverlay:
IlchonConfirmDialog(
  title: '12단어를 적어 두셨나요?',
  confirmLabel: '초기화',
  cancelLabel: '취소',
  destructive: true,
  onConfirm: onConfirm,
  onCancel: onCancel,
);
showIlchonToast(context, '복사했어요');
```

| Component | Notes |
|---|---|
| `IlchonButton` | `primary`, `secondary`, `text`; `loading` disables and shows a spinner; `destructive` uses the danger color; at least touch size |
| `IlchonTextField` | `text`, `pin` (obscured, digits only), `words` (multi-line, no autocorrect); `label` is the accessible name |
| `IlchonAppBar` | `onBack` requires `backLabel`; no title means no header semantics |
| `IlchonConfirmDialog`, `IlchonConfirmOverlay` | callback-driven confirm dialog for declarative `DialogPage` or non-router overlays |
| `IlchonSpinner` | silent unless `semanticLabel` is set |
| `IlchonCard`, `IlchonListRow` | a tappable card needs `semanticLabel`; a row is at least the row height |
| `showIlchonToast` | one toast at a time, announced by the snack bar |
| `IlchonIcon`, `IlchonIconKind` | back, close, copy, check, warning, eye, eyeOff, lock |

Tokens (`IlchonColors`, `IlchonSpace`, `IlchonSize`, ...) are generated from `design/tokens`; do not edit `tokens.g.dart`.
