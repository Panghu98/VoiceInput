import {Check} from '@phosphor-icons/react';
import './input-complete-icon.css';

export default function InputCompleteIcon({animate = true}) {
  return <Check className={`input-complete-icon${animate ? ' input-complete-icon--enter' : ''}`} size={18} weight="bold" aria-hidden="true"/>;
}
