import checklistData from '../../../shared/checklists.json';
import optionData from '../../../shared/options.json';
import riskData from '../../../shared/risk.json';

export interface Option {
  value: string;
  label: string;
}

export interface Checklist {
  title: string;
  sections: { title: string; items: string[] }[];
}

export interface RiskLevel {
  level: string;
  label: string;
  from: number;
  to: number;
}

export const checklists: Record<keyof typeof checklistData, Checklist> = checklistData;
export const options: Record<keyof typeof optionData, Option[]> = optionData;
export const riskScale = riskData.scale;

/** The level of a risk score, which is likelihood times impact. */
export function riskLevel(score: number): RiskLevel {
  const found = riskData.levels.find((level) => score >= level.from && score <= level.to);
  if (!found) throw new RangeError(`No risk level for a score of ${score}`);
  return found;
}

/** Whether a mission with these risk scores has to wait for a CRP. */
export function needsApproval(scores: number[]): boolean {
  return scores.some((score) => score >= riskData.approvalFrom);
}
