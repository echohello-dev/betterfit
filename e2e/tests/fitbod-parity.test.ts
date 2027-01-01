import { expect, resetAndLaunch, test } from './helpers';

// Fitbod-parity checks: multi-gym presets/weights, muscle recovery, units, and
// the Strength & Trends entry point on Targets. Each test launches pristine demo
// data via resetAndLaunch so saved gyms and settings start from defaults.
test('gym settings lists profiles/equipment and applies a preset in one tap', async ({
  device,
  screen,
}) => {
  await resetAndLaunch(device);

  const gymButton = screen.getByTestId('plan-gym');
  await expect(gymButton).toBeVisible();
  await gymButton.tap();

  await expect(screen.getByText('Training location')).toBeVisible();
  await expect(screen.getByText('Quick Add Gym from Preset')).toBeVisible();
  await expect(screen.getByText('Locations')).toBeVisible();

  const preset = screen.getByTestId('gym-preset-homeGym');
  await expect(preset).toBeVisible();
  await preset.tap();

  // The one-tap preset becomes the active location with its equipment applied.
  const activeLocation = screen.getByTestId('gym-location-row').filter({
    hasText: 'Home Gym',
  });
  await activeLocation.scrollIntoViewIfNeeded();
  await expect(activeLocation).toHaveValue('Active');

  const barbell = screen.getByTestId('gym-equipment-barbell');
  await barbell.scrollIntoViewIfNeeded();
  await expect(barbell).toBeVisible();
  await expect(barbell).toHaveValue('Not available');

  // Available Weights controls are wired for the active gym.
  const weightsSection = screen.getByTestId('gym-weights-section');
  await weightsSection.scrollIntoViewIfNeeded();
  await expect(weightsSection).toBeVisible();

  const barWeight = screen.getByTestId('gym-bar-weight');
  await barWeight.scrollIntoViewIfNeeded();
  await expect(barWeight).toBeVisible();

  const maxDumbbell = screen.getByTestId('gym-max-dumbbell');
  await maxDumbbell.scrollIntoViewIfNeeded();
  await expect(maxDumbbell).toBeVisible();

  await screen.getByTestId('gym-settings-done').tap();
});

test('body tab shows recovery readout and muscle readiness rows', async ({ device, screen }) => {
  await resetAndLaunch(device);

  await screen.getByRole('button', { name: 'Body', exact: true }).tap();

  await expect(screen.getByText('Overall recovery')).toBeVisible();
  await expect(screen.getByText('By muscle group')).toBeVisible();

  const chestRow = screen.getByTestId('recovery-row-chest');
  await chestRow.scrollIntoViewIfNeeded();
  await expect(chestRow).toBeVisible();

  const backRow = screen.getByTestId('recovery-row-back');
  await backRow.scrollIntoViewIfNeeded();
  await expect(backRow).toBeVisible();
});

test('profile settings show and toggle lb/kg units', async ({ device, screen }) => {
  await resetAndLaunch(device);

  await screen.getByRole('button', { name: 'Profile', exact: true }).tap();
  await expect(screen.getByText('Guest').first()).toBeVisible();

  await screen.getByRole('button', { name: 'Settings', exact: true }).tap();
  await expect(screen.getByTestId('settings-sheet')).toBeVisible();
  await expect(screen.getByText('Units')).toBeVisible();

  const pounds = screen.getByRole('button').filter({ hasText: 'Pounds (lb)' });
  const kilograms = screen.getByRole('button').filter({ hasText: 'Kilograms (kg)' });
  await expect(pounds).toBeVisible();
  await expect(kilograms).toBeVisible();

  await kilograms.tap();
  await expect(kilograms).toBeVisible();
  await pounds.tap();
  await expect(pounds).toBeVisible();

  await screen.getByTestId('settings-done').tap();
});

test('targets tab exposes the Strength & Trends section', async ({ device, screen }) => {
  await resetAndLaunch(device);

  await screen.getByRole('button', { name: 'Targets', exact: true }).tap();

  await expect(screen.getByText('This week')).toBeVisible();
  await expect(screen.getByText('Weekly targets')).toBeVisible();

  const trendsSection = screen.getByText('Strength & Trends');
  await trendsSection.scrollIntoViewIfNeeded();
  await expect(trendsSection).toBeVisible();

  const trendsCard = screen.getByTestId('targets-open-trends');
  await trendsCard.scrollIntoViewIfNeeded();
  await expect(trendsCard).toBeVisible();
});
